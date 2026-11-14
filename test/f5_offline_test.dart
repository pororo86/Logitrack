import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/data/models/shipment_model.dart';
import 'package:gcmrlogistic/services/location_service.dart';
import 'package:gcmrlogistic/services/outbox/outbox_service.dart';
import 'package:gcmrlogistic/services/outbox/outbox_storage.dart';
import 'package:gcmrlogistic/services/outbox/shipment_projection.dart';
import 'package:gcmrlogistic/services/tracking_service.dart';

import 'support/fake_api.dart';

ShipmentModel _base({
  List<String> dests = const ['pending', 'pending'],
  String status = 'assigned',
}) => ShipmentModel(
  id: 1,
  number: 'INV-1',
  status: status,
  destinations: [
    for (var i = 0; i < dests.length; i++)
      DestinationModel(
        id: i + 1,
        sequence: i + 1,
        name: 'PT ${i + 1}',
        lat: -6.1,
        lng: 106.8,
        status: dests[i],
      ),
  ],
);

ShipmentModel _apply(
  ShipmentModel s,
  String kind, {
  String? type,
  String? next,
}) => ShipmentProjection.apply(s, kind: kind, type: type, nextStep: next);

Map<String, dynamic> _shipmentJson(String status) => {
  'id': 1,
  'shipment_number': 'INV-1',
  'status': {'value': status, 'label': 'Label'},
  'ui_step': 1,
  'next_action': 'loaded',
  'destinations': <Map<String, dynamic>>[],
};

Reply _validationReply(String status) => ok({
  'validation': {
    'gps_valid': true,
    'distance_from_destination': 10.0,
    'validation_radius': 200,
    'status_after': status,
  },
  'shipment': _shipmentJson(status),
});

DioException _offline(RequestOptions o) =>
    DioException(requestOptions: o, type: DioExceptionType.connectionError);

OutboxService _outbox(
  FakeAdapter adapter, {
  void Function(ShipmentModel)? onShipment,
}) {
  final service = OutboxService(
    storage: MemoryOutboxStorage(),
    repository: buildRepository(adapter),
    userId: () => 3,
  );
  service.onShipment = onShipment;
  return service;
}

Map<String, String> _fields(RequestOptions o) =>
    Map.fromEntries((o.data as FormData).fields);

class _FakeSource implements LocationSource {
  final controller = StreamController<GpsFix>.broadcast();

  @override
  Future<void> ensureReady() async {}

  @override
  Stream<GpsFix> positions({required int intervalSeconds}) => controller.stream;
}

GpsFix _fix(double lat) => GpsFix(
  latitude: lat,
  longitude: 106.79,
  accuracy: 8,
  speed: 5,
  heading: 90,
  timestamp: DateTime.now(),
);

Future<void> _settle() => pumpEventQueue(times: 100);

void main() {
  late File photo;

  setUp(() {
    photo = File(
      '${Directory.systemTemp.path}/f5_photo_${DateTime.now().microsecondsSinceEpoch}.jpg',
    )..writeAsBytesSync([1, 2, 3, 4]);
  });

  tearDown(() {
    try {
      if (photo.existsSync()) photo.deleteSync();
    } on FileSystemException {
      // Windows kadang masih menahan berkas sesaat; berkas sementara boleh tersisa.
    }
  });

  // ------------------------------------------------------------ perkiraan status

  test('perkiraan lokal mengikuti urutan status server sampai selesai', () {
    var s = _base();

    s = _apply(s, 'validation', type: 'ready_to_ship');
    expect(
      (s.status, s.nextAction, s.uiStep),
      ('ready_for_loading', 'loaded', 1),
    );

    s = _apply(s, 'validation', type: 'loaded');
    expect((s.status, s.nextAction), ('loaded', 'start'));

    s = _apply(s, 'start');
    expect((s.status, s.nextAction, s.uiStep), ('in_transit', 'arrived', 3));
    expect(s.startTime, isNotNull);

    s = _apply(s, 'validation', type: 'arrived');
    expect(s.status, 'arrived');
    expect(s.destinations.first.status, 'arrived');

    s = _apply(s, 'validation', type: 'unloaded'); // masih ada tujuan kedua
    expect((s.status, s.nextAction), ('next_destination', 'choose_next'));
    expect(s.destinations.map((d) => d.status), ['completed', 'pending']);

    s = _apply(s, 'validation', type: 'departure', next: 'next_destination');
    expect(s.status, 'in_transit');

    s = _apply(s, 'validation', type: 'arrived');
    s = _apply(s, 'validation', type: 'unloaded'); // tujuan terakhir
    expect(s.status, 'unloaded');
    expect(s.progressPercent, 100);

    s = _apply(s, 'validation', type: 'departure', next: 'warehouse');
    expect(s.status, 'warehouse');

    s = _apply(s, 'validation', type: 'warehouse');
    expect((s.status, s.displayStatus), ('completed', 'Selesai'));
    expect(s.completedAt, isNotNull);
  });

  test('kembali ke warehouse lebih awal melewati tujuan yang tersisa', () {
    final s = _apply(
      _base(dests: const ['completed', 'pending'], status: 'next_destination'),
      'validation',
      type: 'departure',
      next: 'warehouse',
    );

    expect(s.status, 'warehouse');
    expect(s.destinations.map((d) => d.status), ['completed', 'skipped']);
  });

  // ------------------------------------------------------------ antrean

  test(
    'tanpa koneksi: bukti diantrekan dan dikirim ulang dengan kode yang sama',
    () async {
      var offline = true;
      final adapter = FakeAdapter((o) {
        if (offline) throw _offline(o);
        return _validationReply('ready_for_loading');
      });
      final outbox = _outbox(adapter);
      await outbox.initialize(observe: false);

      final outcome = await outbox.submitValidation(
        current: _base(),
        type: 'ready_to_ship',
        latitude: -6.2,
        longitude: 106.8,
        accuracy: 8,
        capturedAt: DateTime.now().toUtc(),
        photoPath: photo.path,
      );

      expect(outcome.queued, isTrue);
      expect(outcome.shipment.status, 'ready_for_loading'); // perkiraan lokal
      expect(outbox.pendingCount, 1);

      final clientId = outbox.items.single.id;
      final firstTry = _fields(adapter.calls.first);
      expect(firstTry['client_uuid'], clientId);
      expect(firstTry.containsKey('queued'), isFalse);

      offline = false;
      await outbox.flush();

      expect(outbox.pendingCount, 0);
      final retry = _fields(adapter.calls.last);
      expect(retry['client_uuid'], clientId);
      expect(retry['queued'], '1');
    },
  );

  test('urutan antrean terjaga dan yang baru tidak menyalip', () async {
    var offline = true;
    final adapter = FakeAdapter((o) {
      if (offline) throw _offline(o);
      return _validationReply('loaded');
    });
    final outbox = _outbox(adapter);
    await outbox.initialize(observe: false);

    final first = await outbox.submitValidation(
      current: _base(),
      type: 'ready_to_ship',
      latitude: -6.2,
      longitude: 106.8,
      accuracy: 8,
      capturedAt: DateTime.now().toUtc(),
      photoPath: photo.path,
    );
    await outbox.submitValidation(
      current: first.shipment,
      type: 'loaded',
      latitude: -6.2,
      longitude: 106.8,
      accuracy: 8,
      capturedAt: DateTime.now().toUtc(),
      photoPath: photo.path,
    );
    expect(outbox.pendingCount, 2);

    offline = false;
    final before = adapter.calls.length;
    await outbox.flush();

    expect(outbox.pendingCount, 0);
    final order = adapter.calls
        .skip(before)
        .map((o) => _fields(o)['validation_type'])
        .toList();
    expect(order, ['ready_to_ship', 'loaded']);
  });

  test(
    'ditolak server: item ditandai dan antrean berhenti, bisa dicoba lagi',
    () async {
      var reject = true;
      final adapter = FakeAdapter((o) {
        if (o.path == '/shipments/1/validations' && reject) {
          reject = false;
          return const Reply(422, {
            'success': false,
            'message': 'Anda berjarak 380 m dari PT 1.',
            'errors': {'reason': 'gps_out_of_radius'},
          });
        }
        throw _offline(o); // saat mengantre: offline
      });
      final outbox = _outbox(adapter);
      await outbox.initialize(observe: false);

      // dua item diantrekan saat offline (percobaan langsung gagal jaringan)
      reject = false;
      final first = await outbox.submitValidation(
        current: _base(status: 'in_transit'),
        type: 'arrived',
        latitude: -6.2,
        longitude: 106.8,
        accuracy: 8,
        capturedAt: DateTime.now().toUtc(),
        photoPath: photo.path,
      );
      await outbox.start(current: first.shipment);
      expect(outbox.pendingCount, 2);

      // server kini menjawab: item pertama ditolak
      reject = true;
      final before = adapter.calls.length;
      await outbox.flush();

      expect(outbox.failedCount, 1);
      expect(outbox.items.first.failure, contains('380 m'));
      expect(outbox.pendingCount, 1); // item kedua menunggu
      expect(adapter.calls.length - before, 1); // item kedua tidak dicoba

      // tidak ada yang dikirim lagi sampai pengguna memutuskan
      await outbox.flush();
      expect(adapter.calls.length - before, 1);
    },
  );

  test('overlay menumpangkan antrean ke data server', () async {
    final adapter = FakeAdapter((o) => throw _offline(o));
    final outbox = _outbox(adapter);
    await outbox.initialize(observe: false);

    final first = await outbox.submitValidation(
      current: _base(),
      type: 'ready_to_ship',
      latitude: -6.2,
      longitude: 106.8,
      accuracy: 8,
      capturedAt: DateTime.now().toUtc(),
      photoPath: photo.path,
    );
    await outbox.submitValidation(
      current: first.shipment,
      type: 'loaded',
      latitude: -6.2,
      longitude: 106.8,
      accuracy: 8,
      capturedAt: DateTime.now().toUtc(),
      photoPath: photo.path,
    );

    // data server masih "assigned"; tampilan menampilkan yang sudah dikerjakan
    expect(outbox.overlay(_base()).status, 'loaded');
    // pengiriman lain tidak terpengaruh
    expect(outbox.overlay(_base().copyWith(status: 'assigned')).id, 1);
  });

  test(
    'mulai perjalanan offline diantrekan dan memperkirakan in_transit',
    () async {
      final adapter = FakeAdapter((o) => throw _offline(o));
      final outbox = _outbox(adapter);
      await outbox.initialize(observe: false);

      final outcome = await outbox.start(current: _base(status: 'loaded'));

      expect(outcome.queued, isTrue);
      expect(outcome.shipment.status, 'in_transit');
      expect(outbox.items.single.kind, 'start');
    },
  );

  test('muat ulang dari server membuang antrean pengiriman itu', () async {
    var offline = true;
    final adapter = FakeAdapter((o) {
      if (o.path == '/shipments/1' && !offline)
        return ok(_shipmentJson('in_transit'));
      throw _offline(o);
    });
    ShipmentModel? synced;
    final outbox = _outbox(adapter, onShipment: (s) => synced = s);
    await outbox.initialize(observe: false);

    await outbox.start(current: _base(status: 'loaded'));
    expect(outbox.hasWork, isTrue);

    // offline: gagal dan tidak ada yang dibuang
    await expectLater(outbox.resetShipment(1), throwsA(anything));
    expect(outbox.hasWork, isTrue);

    offline = false;
    final fresh = await outbox.resetShipment(1);

    expect(fresh.status, 'in_transit');
    expect(outbox.hasWork, isFalse);
    expect(synced?.status, 'in_transit');
  });

  // ------------------------------------------------------------ pelacakan

  test('titik yang tertahan saat offline dikirim terlama dulu setelah koneksi pulih', () async {
    var offline = true;
    final adapter = FakeAdapter((o) {
      if (offline) throw _offline(o);
      return ok({'stored': true, 'reason': null, 'interval_seconds': 10});
    });
    final source = _FakeSource();
    final s = buildServices(adapter, source: source);

    s.tracking.onShipment(
      ShipmentModel(id: 1, number: 'INV-1', status: 'in_transit'),
    );
    await _settle();

    source.controller.add(
      _fix(-6.100),
    ); // titik pertama: langsung dicoba, gagal
    await _settle();
    expect(s.tracking.status, TrackingStatus.offline);
    expect(s.tracking.backlogCount, 1);

    source.controller.add(_fix(-6.200)); // titik kedua
    await _settle();
    await s.tracking.sendNow(); // masih offline
    expect(s.tracking.status, TrackingStatus.offline);

    offline = false;
    final before = adapter.calls.length;
    await s.tracking.sendNow();

    final sent = adapter.calls
        .skip(before)
        .map((o) => (o.data as Map)['latitude'])
        .toList();
    expect(sent, [-6.100, -6.200]); // urutan waktu
    expect(s.tracking.backlogCount, 0);
    expect(s.tracking.status, TrackingStatus.active);

    await s.tracking.stop();
  });

  test(
    'tracking_not_active tidak menghentikan pelacakan selama masih ada antrean',
    () async {
      final adapter = FakeAdapter(
        (_) => const Reply(409, {
          'success': false,
          'message': 'Pelacakan lokasi hanya aktif selama perjalanan.',
          'errors': {'reason': 'tracking_not_active'},
        }),
      );
      final source = _FakeSource();
      final s = buildServices(adapter, source: source);
      s.tracking.hasPendingWork = () => true;

      s.tracking.onShipment(
        ShipmentModel(id: 1, number: 'INV-1', status: 'in_transit'),
      );
      await _settle();
      source.controller.add(_fix(-6.1));
      await _settle();

      expect(
        s.tracking.status,
        TrackingStatus.offline,
      ); // tetap hidup, menunggu sinkron
      expect(s.tracking.message, contains('tersinkron'));

      await s.tracking.stop();
    },
  );
}
