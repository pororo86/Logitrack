import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/network/api_exception.dart';
import '../data/models/shipment_model.dart';
import '../data/repositories/shipment_repository.dart';
import 'location_service.dart';

enum TrackingStatus { stopped, starting, active, offline, blocked }

/// Sumber posisi. Dipisah supaya bisa diganti saat pengujian.
abstract class LocationSource {
  Future<void> ensureReady();
  Stream<GpsFix> positions({required int intervalSeconds});
}

class DeviceLocationSource implements LocationSource {
  DeviceLocationSource([LocationService? service])
    : _service = service ?? LocationService();

  final LocationService _service;

  @override
  Future<void> ensureReady() => _service.ensureReady();

  @override
  Stream<GpsFix> positions({required int intervalSeconds}) =>
      _service.stream(intervalSeconds: intervalSeconds);
}

class _Point {
  const _Point(this.fix, this.at);

  final GpsFix fix;
  final DateTime at;
}

enum _Delivery { sent, dropped, retryLater, stop }

/// Mengirim posisi driver ke server selama pengiriman berjalan.
class TrackingService extends ChangeNotifier {
  TrackingService({
    required LocationSource source,
    required ShipmentRepository repository,
    int defaultIntervalSeconds = 10,
  }) : _source = source,
       _repository = repository,
       _intervalSeconds = defaultIntervalSeconds;

  /// Status pengiriman di server yang memerlukan pelacakan.
  static const trackableStatuses = {
    'in_transit',
    'arrived',
    'unloading',
    'unloaded',
    'next_destination',
    'warehouse',
  };

  /// Server menolak titik yang lebih tua dari 15 menit, jadi tampungan dibatasi.
  static const _maxBacklog = 100;
  static const _maxBacklogAge = Duration(minutes: 14);

  final LocationSource _source;
  final ShipmentRepository _repository;

  /// Diisi AppServices: true bila masih ada pekerjaan antrean (server mungkin belum
  /// tahu perjalanan sudah dimulai).
  bool Function()? hasPendingWork;

  TrackingStatus _status = TrackingStatus.stopped;
  String? _message;
  int? _shipmentId;
  int _intervalSeconds;

  GpsFix? _latest;
  DateTime? _latestAt;
  DateTime?
  _sentAt; // posisi terakhir yang sudah ditangani (terkirim atau ditampung)
  DateTime? _lastOkAt;

  final List<_Point> _backlog = [];

  StreamSubscription<GpsFix>? _sub;
  Timer? _timer;
  bool _sending = false;

  TrackingStatus get status => _status;
  String? get message => _message;
  GpsFix? get latestFix => _latest;
  DateTime? get lastSentAt => _lastOkAt;
  int get intervalSeconds => _intervalSeconds;
  int get backlogCount => _backlog.length;
  bool get isRunning => _shipmentId != null;

  /// Dipanggil setiap kali data pengiriman tiba (null = tidak ada yang aktif).
  void onShipment(ShipmentModel? shipment) {
    if (shipment != null && trackableStatuses.contains(shipment.status)) {
      unawaited(start(shipment.id));
    } else {
      unawaited(stop());
    }
  }

  Future<void> start(int shipmentId) async {
    final running =
        _shipmentId == shipmentId &&
        (_status == TrackingStatus.active ||
            _status == TrackingStatus.starting ||
            _status == TrackingStatus.offline);
    if (running) return;

    await stop(notify: false);
    _shipmentId = shipmentId;
    _message = null;
    _set(TrackingStatus.starting);

    await _openStream();
    if (_shipmentId != shipmentId) return; // dihentikan selagi menunggu izin

    _timer?.cancel();
    _timer = Timer.periodic(
      Duration(seconds: _intervalSeconds),
      (_) => sendNow(),
    );
  }

  Future<void> stop({String? message, bool notify = true}) async {
    _timer?.cancel();
    _timer = null;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();

    _shipmentId = null;
    _latest = null;
    _latestAt = null;
    _sentAt = null;
    _lastOkAt = null;
    _backlog.clear();
    _message = message;

    if (notify) {
      _set(TrackingStatus.stopped);
    } else {
      _status = TrackingStatus.stopped;
    }
  }

  /// Coba lagi setelah GPS atau izin diperbaiki.
  Future<void> retry() async {
    final id = _shipmentId;
    if (id == null) return;
    await start(id);
  }

  /// Mengirim titik tertunda (terlama dulu), lalu posisi terbaru.
  Future<void> sendNow() async {
    final id = _shipmentId;
    if (id == null || _sending) return;

    // Pulih dari GPS mati atau izin dicabut.
    if (_sub == null) {
      await _openStream();
      if (_sub == null) return;
    }

    _sending = true;
    try {
      // 1. Titik yang tertahan saat offline.
      while (_backlog.isNotEmpty && _shipmentId == id) {
        final point = _backlog.first;

        if (DateTime.now().toUtc().difference(point.at) > _maxBacklogAge) {
          _backlog.removeAt(0); // sudah terlalu tua, server pasti menolak
          continue;
        }

        final outcome = await _deliver(id, point);
        if (outcome == _Delivery.retryLater) return;

        _backlog.removeAt(0);
        if (outcome == _Delivery.stop) return;
      }

      // 2. Posisi terbaru.
      final fix = _latest;
      final at = _latestAt;
      if (_shipmentId != id || fix == null || at == null || at == _sentAt)
        return;

      final point = _Point(fix, at);
      final outcome = await _deliver(id, point);
      if (outcome == _Delivery.stop) return;

      if (outcome == _Delivery.retryLater) _addToBacklog(point);
      _sentAt =
          at; // tidak diproses dua kali; yang gagal sudah ada di tampungan
    } finally {
      _sending = false;
    }
  }

  // ------------------------------------------------------------ internal

  Future<_Delivery> _deliver(int id, _Point p) async {
    try {
      final ack = await _repository.sendLocation(
        latitude: p.fix.latitude,
        longitude: p.fix.longitude,
        accuracy: p.fix.accuracy,
        speed: p.fix.speed >= 0 ? p.fix.speed : null,
        heading: p.fix.heading >= 0 ? p.fix.heading : null,
        recordedAt: p.at,
      );
      if (_shipmentId != id) return _Delivery.stop;

      _lastOkAt = DateTime.now();
      _message = null;
      _adoptInterval(ack.intervalSeconds);
      _set(TrackingStatus.active);
      return _Delivery.sent;
    } on ApiException catch (e) {
      if (_shipmentId != id) return _Delivery.stop;
      return _handleError(e);
    }
  }

  _Delivery _handleError(ApiException e) {
    // Sesi habis ditangani global (kembali ke login).
    if (e.isUnauthorized) {
      unawaited(stop());
      return _Delivery.stop;
    }

    final pending = hasPendingWork?.call() ?? false;

    // Akun tidak berhak, atau server menyatakan pelacakan tidak diperlukan lagi.
    if (e.statusCode == 403 ||
        (e.reason == 'tracking_not_active' && !pending)) {
      unawaited(stop(message: e.message));
      return _Delivery.stop;
    }

    // Perjalanan sudah dimulai di aplikasi tetapi belum sampai ke server.
    if (e.reason == 'tracking_not_active' && pending) {
      _message = 'Menunggu data pengiriman tersinkron ke server.';
      _set(TrackingStatus.offline);
      return _Delivery.retryLater;
    }

    // Jaringan, terlalu banyak permintaan, gangguan server: coba lagi nanti.
    if (e.statusCode == null || e.statusCode == 429 || e.statusCode! >= 500) {
      _message = e.statusCode == null
          ? 'Tidak ada koneksi. Posisi dikirim ulang otomatis.'
          : e.message;
      _set(TrackingStatus.offline);
      return _Delivery.retryLater;
    }

    // Ditolak dan tidak akan pernah berhasil (mis. jam perangkat salah): titik dibuang.
    _message = e.message;
    _set(TrackingStatus.offline);
    return _Delivery.dropped;
  }

  void _addToBacklog(_Point point) {
    _backlog.add(point);
    if (_backlog.length > _maxBacklog) _backlog.removeAt(0);
  }

  Future<void> _openStream() async {
    final old = _sub;
    _sub = null;
    await old?.cancel();

    try {
      await _source.ensureReady();
    } on LocationException catch (e) {
      _message = e.message;
      _set(TrackingStatus.blocked);
      return;
    }

    if (_shipmentId == null) return;

    _sub = _source
        .positions(intervalSeconds: _intervalSeconds)
        .listen(
          _onFix,
          onError: (Object _) {
            // GPS dimatikan atau izin dicabut saat berjalan.
            final broken = _sub;
            _sub = null;
            broken?.cancel();
            _message =
                'Sinyal GPS terputus. Pastikan lokasi perangkat menyala.';
            _set(TrackingStatus.blocked);
          },
        );

    if (_status == TrackingStatus.blocked) {
      _message = null;
      _set(TrackingStatus.starting);
    }
  }

  void _onFix(GpsFix fix) {
    final firstFix = _latest == null;
    _latest = fix;
    _latestAt = DateTime.now().toUtc();
    notifyListeners();

    // Posisi pertama langsung dikirim, tidak menunggu pewaktu.
    if (firstFix) unawaited(sendNow());
  }

  void _adoptInterval(int seconds) {
    final next = seconds.clamp(5, 120);
    if (next == _intervalSeconds) return;

    _intervalSeconds = next;
    if (_timer != null) {
      _timer!.cancel();
      _timer = Timer.periodic(Duration(seconds: next), (_) => sendNow());
    }
  }

  void _set(TrackingStatus status) {
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
