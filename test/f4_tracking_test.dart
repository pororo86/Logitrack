import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/data/models/shipment_model.dart';
import 'package:gcmrlogistic/services/location_service.dart';
import 'package:gcmrlogistic/services/tracking_service.dart';

import 'support/fake_api.dart';

class _FakeSource implements LocationSource {
  final controller = StreamController<GpsFix>.broadcast();
  LocationException? failWith;
  int opened = 0;

  @override
  Future<void> ensureReady() async {
    if (failWith != null) throw failWith!;
  }

  @override
  Stream<GpsFix> positions({required int intervalSeconds}) {
    opened++;
    return controller.stream;
  }
}

GpsFix _fix({double lat = -6.126617, double lng = 106.798412}) => GpsFix(
  latitude: lat,
  longitude: lng,
  accuracy: 8,
  speed: 10,
  heading: 90,
  timestamp: DateTime.now(),
);

ShipmentModel _shipment(String status) =>
    ShipmentModel(id: 7, number: 'INV-1', status: status);

Reply _ack({int interval = 10, bool stored = true}) => ok({
  'stored': stored,
  'reason': null,
  'interval_seconds': interval,
  'server_time': '2026-11-10T00:00:00+00:00',
  'location': null,
});

Future<void> _settle() => pumpEventQueue(times: 100);

void main() {
  test('pengiriman berjalan: posisi pertama langsung dikirim dengan format yang benar', () async {
    final source = _FakeSource();
    final adapter = FakeAdapter((_) => _ack());
    final s = buildServices(adapter, source: source);

    s.tracking.onShipment(_shipment('in_transit'));
    await _settle();
    expect(s.tracking.status, TrackingStatus.starting);

    source.controller.add(_fix());
    await _settle();

    final call = adapter.calls.single;
    expect(call.method, 'POST');
    expect(call.path, '/driver/location');

    final body = call.data as Map<String, dynamic>;
    expect(body['latitude'], -6.126617);
    expect(body['longitude'], 106.798412);
    expect(body['accuracy'], 8);
    expect(body['speed'], 10);
    expect(body['heading'], 90);
    expect((body['recorded_at'] as String).endsWith('Z'), isTrue);

    expect(s.tracking.status, TrackingStatus.active);
    expect(s.tracking.lastSentAt, isNotNull);

    await s.tracking.stop();
  });

  test('tahap yang tidak memerlukan pelacakan tidak membuka GPS', () async {
    final source = _FakeSource();
    final s = buildServices(FakeAdapter((_) => _ack()), source: source);

    for (final status in [
      'assigned',
      'ready_for_loading',
      'loaded',
      'completed',
    ]) {
      s.tracking.onShipment(_shipment(status));
    }
    await _settle();

    expect(source.opened, 0);
    expect(s.tracking.status, TrackingStatus.stopped);
  });

  test('tidak ada pengiriman aktif menghentikan pelacakan', () async {
    final source = _FakeSource();
    final s = buildServices(FakeAdapter((_) => _ack()), source: source);

    s.tracking.onShipment(_shipment('in_transit'));
    await _settle();
    expect(source.controller.hasListener, isTrue);

    s.tracking.onShipment(null);
    await _settle();

    expect(s.tracking.status, TrackingStatus.stopped);
    expect(source.controller.hasListener, isFalse);
  });

  test('interval dari server dipakai dan dibatasi 5..120 detik', () async {
    final source = _FakeSource();
    var interval = 15;
    final adapter = FakeAdapter((_) => _ack(interval: interval));
    final s = buildServices(adapter, source: source);

    s.tracking.onShipment(_shipment('in_transit'));
    await _settle();
    source.controller.add(_fix());
    await _settle();
    expect(s.tracking.intervalSeconds, 15);

    interval = 1;
    source.controller.add(_fix(lat: -6.13));
    await _settle();
    await s.tracking.sendNow();
    expect(s.tracking.intervalSeconds, 5);

    await s.tracking.stop();
  });

  test(
    'gangguan jaringan atau server: offline, lalu pulih dengan sendirinya',
    () async {
      final source = _FakeSource();
      var n = 0;
      final adapter = FakeAdapter(
        (_) => ++n == 1
            ? const Reply(500, {
                'success': false,
                'message': 'rusak',
                'errors': {},
              })
            : _ack(),
      );
      final s = buildServices(adapter, source: source);

      s.tracking.onShipment(_shipment('in_transit'));
      await _settle();
      source.controller.add(_fix());
      await _settle();

      expect(s.tracking.status, TrackingStatus.offline);
      expect(s.tracking.message, isNotNull);

      await s.tracking.sendNow(); // percobaan berikutnya (pewaktu)
      expect(s.tracking.status, TrackingStatus.active);
      expect(s.tracking.message, isNull);
      expect(adapter.calls, hasLength(2));

      await s.tracking.stop();
    },
  );

  test(
    'server menyatakan pelacakan tidak aktif: berhenti dengan pesan',
    () async {
      final source = _FakeSource();
      final adapter = FakeAdapter(
        (_) => const Reply(409, {
          'success': false,
          'message': 'Pelacakan lokasi hanya aktif selama perjalanan.',
          'errors': {'reason': 'tracking_not_active'},
        }),
      );
      final s = buildServices(adapter, source: source);

      s.tracking.onShipment(_shipment('in_transit'));
      await _settle();
      source.controller.add(_fix());
      await _settle();

      expect(s.tracking.status, TrackingStatus.stopped);
      expect(s.tracking.message, contains('Pelacakan'));
      expect(source.controller.hasListener, isFalse);
    },
  );

  test(
    'GPS mati: terblokir dengan pesan, lalu pulih saat GPS menyala',
    () async {
      final source = _FakeSource()
        ..failWith = const LocationException(
          'GPS di perangkat mati. Aktifkan lokasi lalu coba lagi.',
          canOpenLocationSettings: true,
        );
      final adapter = FakeAdapter((_) => _ack());
      final s = buildServices(adapter, source: source);

      s.tracking.onShipment(_shipment('in_transit'));
      await _settle();

      expect(s.tracking.status, TrackingStatus.blocked);
      expect(s.tracking.message, contains('GPS'));
      expect(adapter.calls, isEmpty);

      source.failWith = null;
      await s.tracking.sendNow(); // pewaktu mencoba membuka ulang aliran posisi
      source.controller.add(_fix());
      await _settle();

      expect(s.tracking.status, TrackingStatus.active);
      expect(adapter.calls, hasLength(1));

      await s.tracking.stop();
    },
  );
}
