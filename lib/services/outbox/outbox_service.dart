import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../core/network/api_exception.dart';
import '../../data/models/shipment_model.dart';
import '../../data/repositories/shipment_repository.dart';
import 'outbox_item.dart';
import 'outbox_storage.dart';
import 'shipment_projection.dart';

/// Hasil pengiriman: langsung diterima server, atau disimpan di antrean.
class OutboxOutcome {
  const OutboxOutcome({
    required this.queued,
    required this.shipment,
    this.result,
  });

  final bool queued;

  /// Data server (bila langsung berhasil) atau perkiraan lokal (bila diantrekan).
  final ShipmentModel shipment;
  final ValidationResult? result;
}

/// Kode unik 36 karakter berbentuk UUID v4.
String newClientId() {
  final r = Random.secure();
  String hex(int n) =>
      List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();

  return '${hex(8)}-${hex(4)}-4${hex(3)}-${(8 + r.nextInt(4)).toRadixString(16)}${hex(3)}-${hex(12)}';
}

/// Antrean pekerjaan ke server. Dikirim berurutan; berhenti di item pertama yang
/// ditolak server. Item gagal karena jaringan dicoba lagi otomatis.
class OutboxService extends ChangeNotifier with WidgetsBindingObserver {
  OutboxService({
    required OutboxStorage storage,
    required ShipmentRepository repository,
    required int? Function() userId,
    bool Function()? isOnline,
  }) : _storage = storage,
       _repository = repository,
       _userId = userId,
       _isOnline = isOnline ?? (() => false);

  final OutboxStorage _storage;
  final ShipmentRepository _repository;
  final int? Function() _userId;
  final bool Function() _isOnline;

  List<OutboxItem> _items = [];
  Timer? _timer;
  Future<void>? _running;

  /// Dipanggil setiap kali data pengiriman dari server tiba (sudah ditimpa item yang masih menunggu).
  void Function(ShipmentModel shipment)? onShipment;

  /// Milik pengguna yang sedang masuk.
  List<OutboxItem> get items {
    final user = _userId();
    return _items.where((i) => i.userId == user).toList(growable: false);
  }

  int get pendingCount => items.where((i) => !i.isFailed).length;
  int get failedCount => items.where((i) => i.isFailed).length;
  bool get hasWork => items.isNotEmpty;
  bool get isFlushing => _running != null;

  bool hasPendingFor(int shipmentId) =>
      items.any((i) => i.shipmentId == shipmentId);

  Future<void> initialize({bool observe = true}) async {
    _items = await _storage.load();

    if (observe) {
      WidgetsBinding.instance.addObserver(this);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => flush());
    }

    notifyListeners();
    unawaited(flush());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(flush());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ------------------------------------------------------------ tampilan konsisten

  /// Menerapkan item yang masih menunggu ke data server, supaya tampilan sama dengan
  /// yang sudah dikerjakan driver. Berhenti di item pertama yang ditolak.
  ShipmentModel overlay(ShipmentModel s) {
    var out = s;

    for (final item in items.where((i) => i.shipmentId == s.id)) {
      if (item.isFailed) break;
      out = ShipmentProjection.apply(
        out,
        kind: item.kind,
        type: item.type,
        nextStep: item.nextStep,
      );
    }

    return out;
  }

  // ------------------------------------------------------------ mengirim

  Future<OutboxOutcome> submitValidation({
    required ShipmentModel current,
    required String type,
    required double latitude,
    required double longitude,
    required double accuracy,
    required DateTime capturedAt,
    required String photoPath,
    String? nextStep,
  }) async {
    final id = newClientId();

    // Ada yang masih antre: yang baru ikut antre supaya urutannya terjaga.
    if (!hasPendingFor(current.id)) {
      try {
        final result = await _repository.submitValidation(
          shipmentId: current.id,
          type: type,
          latitude: latitude,
          longitude: longitude,
          accuracy: accuracy,
          capturedAt: capturedAt,
          photoPath: photoPath,
          nextStep: nextStep,
          clientId: id,
        );
        return OutboxOutcome(
          queued: false,
          shipment: result.shipment,
          result: result,
        );
      } on ApiException catch (e) {
        if (!_isNetworkError(e)) rethrow;
        // Tidak ada koneksi: simpan di antrean (kode yang sama, jadi aman bila sebenarnya sudah masuk).
      }
    }

    final kept = await _storage.keepPhoto(photoPath, id);
    final item = OutboxItem(
      id: id,
      userId: _userId() ?? 0,
      shipmentId: current.id,
      kind: 'validation',
      type: type,
      nextStep: nextStep,
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      capturedAt: capturedAt,
      photoPath: kept,
      createdAt: DateTime.now().toUtc(),
    );

    return _enqueue(item, current);
  }

  Future<OutboxOutcome> start({required ShipmentModel current}) =>
      _simple('start', current, () => _repository.start(current.id));

  Future<OutboxOutcome> complete({required ShipmentModel current}) =>
      _simple('complete', current, () => _repository.complete(current.id));

  Future<OutboxOutcome> _simple(
    String kind,
    ShipmentModel current,
    Future<ShipmentModel> Function() send,
  ) async {
    if (!hasPendingFor(current.id)) {
      try {
        return OutboxOutcome(queued: false, shipment: await send());
      } on ApiException catch (e) {
        if (!_isNetworkError(e)) rethrow;
      }
    }

    final item = OutboxItem(
      id: newClientId(),
      userId: _userId() ?? 0,
      shipmentId: current.id,
      kind: kind,
      createdAt: DateTime.now().toUtc(),
    );

    return _enqueue(item, current);
  }

  Future<OutboxOutcome> _enqueue(OutboxItem item, ShipmentModel current) async {
    _items.add(item);
    await _persist();

    // Koneksi tampak baik tetapi masih ada antrean: kirim sekarang juga.
    if (_isOnline()) unawaited(flush());

    return OutboxOutcome(
      queued: true,
      shipment: ShipmentProjection.apply(
        current,
        kind: item.kind,
        type: item.type,
        nextStep: item.nextStep,
      ),
    );
  }

  /// Mengirim antrean satu per satu. Aman dipanggil berulang (satu proses sekali jalan).
  Future<void> flush() {
    final running = _running;
    if (running != null) return running;

    if (_userId() == null || items.isEmpty) return Future.value();

    final run = _flushAll().whenComplete(() {
      _running = null;
      notifyListeners();
    });
    _running = run;
    notifyListeners();

    return run;
  }

  Future<void> _flushAll() async {
    while (true) {
      final queue = items;
      if (queue.isEmpty) return;

      final item = queue.first;
      if (item.isFailed) return; // menunggu keputusan pengguna

      try {
        final shipment = await _send(item);
        await _remove(item);
        onShipment?.call(overlay(shipment));
      } on ApiException catch (e) {
        if (e.isUnauthorized) return; // sesi habis ditangani global
        item.attempts++;
        if (!_isTransient(e)) item.failure = e.message;
        await _persist();
        return;
      } on FileSystemException {
        item.failure = 'Foto bukti tidak ditemukan di perangkat.';
        await _persist();
        return;
      } catch (_) {
        item.failure = 'Data antrean tidak dapat diproses.';
        await _persist();
        return;
      }
    }
  }

  Future<ShipmentModel> _send(OutboxItem item) async {
    switch (item.kind) {
      case 'start':
        return _repository.start(item.shipmentId);
      case 'complete':
        return _repository.complete(item.shipmentId);
      default:
        final result = await _repository.submitValidation(
          shipmentId: item.shipmentId,
          type: item.type!,
          latitude: item.latitude!,
          longitude: item.longitude!,
          accuracy: item.accuracy!,
          capturedAt: item.capturedAt!,
          photoPath: item.photoPath!,
          nextStep: item.nextStep,
          clientId: item.id,
          queued: true,
        );
        return result.shipment;
    }
  }

  // ------------------------------------------------------------ penyelesaian masalah

  /// Mencoba ulang item yang ditolak (mis. setelah kondisi diperbaiki).
  Future<void> retryFailed() async {
    for (final item in items.where((i) => i.isFailed)) {
      item.failure = null;
    }
    await _persist();
    await flush();
  }

  /// Membuang seluruh antrean pengiriman ini dan memuat status terbaru dari server.
  /// Dipakai bila server menolak sesuatu dan driver harus mengulang dari status server.
  Future<ShipmentModel> resetShipment(int shipmentId) async {
    final fresh = await _repository.show(
      shipmentId,
    ); // gagal = tidak ada yang dihapus

    final user = _userId();
    final removed = _items
        .where((i) => i.shipmentId == shipmentId && i.userId == user)
        .toList();
    for (final item in removed) {
      await _storage.deletePhoto(item.photoPath);
    }
    _items.removeWhere((i) => i.shipmentId == shipmentId && i.userId == user);
    await _persist();

    onShipment?.call(fresh);
    return fresh;
  }

  /// Menghapus semua antrean pengguna ini (saat keluar akun atas pilihan sendiri).
  Future<void> clearAll() async {
    final user = _userId();
    for (final item in _items.where((i) => i.userId == user)) {
      await _storage.deletePhoto(item.photoPath);
    }
    _items.removeWhere((i) => i.userId == user);
    await _persist();
  }

  // ------------------------------------------------------------ internal

  Future<void> _remove(OutboxItem item) async {
    _items.remove(item);
    await _storage.deletePhoto(item.photoPath);
    await _persist();
  }

  Future<void> _persist() async {
    await _storage.save(_items);
    notifyListeners();
  }

  /// Tanpa jawaban dari server.
  bool _isNetworkError(ApiException e) => e.statusCode == null;

  /// Boleh dicoba lagi nanti: jaringan, terlalu banyak permintaan, gangguan server.
  bool _isTransient(ApiException e) =>
      e.statusCode == null || e.statusCode == 429 || e.statusCode! >= 500;
}
