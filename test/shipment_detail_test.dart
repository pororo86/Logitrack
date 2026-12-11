import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/core/theme/app_theme.dart';
import 'package:gcmrlogistic/core/utils/wib_format.dart';
import 'package:gcmrlogistic/data/models/shipment_detail_model.dart';
import 'package:gcmrlogistic/features/history/shipment_detail_screen.dart';

Map<String, dynamic> sampleJson() => {
  'id': 7,
  'shipment_number': 'INV-20261209-0001',
  'status': {'value': 'in_transit', 'label': 'Dalam Perjalanan'},
  'display_status': 'Berjalan',
  'is_late': false,
  'return_to_warehouse': true,
  'cargo_type': 'Elektronik',
  'package_count': 12,
  'total_weight_kg': 350.5,
  'eta_at': '2026-12-09T08:00:00+00:00',
  'start_time': '2026-12-09T01:30:00+00:00',
  'completed_at': null,
  'created_at': '2026-12-09T01:00:00+00:00',
  'driver': {'id': 1, 'driver_code': 'DRV-001', 'name': 'Firmansyah'},
  'vehicle': {
    'id': 1,
    'plate_number': 'B 9648 CRU',
    'type': 'Mitsubishi Canter',
  },
  'warehouse': {
    'id': 9,
    'name': 'Warehouse Pusat',
    'address': 'Jl. Industri 1',
    'city': 'Cikarang',
  },
  'progress': {'done': 1, 'total': 2, 'percent': 50},
  'destinations': [
    {
      'id': 2,
      'sequence': 2,
      'company_name': 'PT Dua Mitra',
      'address': 'Jl. B No. 2',
      'city': 'Jakarta Pusat',
      'status': {'value': 'pending', 'label': 'Menunggu'},
      'arrival_time': null,
      'completed_at': null,
    },
    {
      'id': 1,
      'sequence': 1,
      'company_name': 'PT Satu Jaya',
      'address': 'Jl. A No. 1',
      'city': 'Jakarta Utara',
      'status': {'value': 'completed', 'label': 'Selesai'},
      'arrival_time': '2026-12-09T02:15:00+00:00',
      'completed_at': '2026-12-09T02:40:00+00:00',
    },
  ],
};

Future<void> pumpDetail(
  WidgetTester tester, {
  required ShipmentDetailLoader loader,
  Size size = const Size(390, 2400),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ShipmentDetailScreen(
        id: 7,
        number: 'INV-20261209-0001',
        loader: loader,
      ),
    ),
  );
}

void main() {
  group('format WIB', () {
    test('mengubah UTC ke WIB', () {
      expect(
        wibDateTime(DateTime.utc(2026, 12, 9, 8)),
        '9 Des 2026, 15.00 WIB',
      );
      expect(wibTime(DateTime.utc(2026, 12, 9, 8, 5)), '15.05 WIB');
    });

    test('melewati pergantian hari dan tahun', () {
      expect(
        wibDateTime(DateTime.utc(2026, 12, 31, 20, 5)),
        '1 Jan 2027, 03.05 WIB',
      );
    });

    test('nilai kosong menjadi tanda hubung', () {
      expect(wibDateTime(null), '-');
      expect(wibDate(null), '-');
      expect(wibTime(null), '-');
    });
  });

  group('ShipmentDetail.fromJson', () {
    test('membaca semua bagian dan mengurutkan tujuan', () {
      final d = ShipmentDetail.fromJson(sampleJson());

      expect(d.number, 'INV-20261209-0001');
      expect(d.displayStatus, 'Berjalan');
      expect(d.vehiclePlate, 'B 9648 CRU');
      expect(d.driverCode, 'DRV-001');
      expect(d.totalWeightKg, 350.5);
      expect(d.progressDone, 1);
      expect(d.progressTotal, 2);
      expect(d.destinations.map((x) => x.sequence), [1, 2]);
      expect(d.destinations.first.isDone, isTrue);
      expect(d.destinations.first.name, 'PT Satu Jaya');
    });

    test('tidak gagal bila bagian opsional tidak ada', () {
      final d = ShipmentDetail.fromJson({
        'id': 1,
        'shipment_number': 'INV-1',
        'status': 'draft',
      });

      expect(d.destinations, isEmpty);
      expect(d.displayStatus, 'Menunggu');
      expect(d.vehiclePlate, isNull);
      expect(d.warehouseName, isNull);
      expect(d.progressPercent, 0);
    });

    test(
      'display_status boleh teks atau objek, dan diturunkan bila kosong',
      () {
        expect(
          ShipmentDetail.fromJson({
            'id': 1,
            'shipment_number': 'A',
            'status': 'completed',
            'display_status': {'value': 'done', 'label': 'Selesai'},
          }).displayStatus,
          'Selesai',
        );
        expect(
          ShipmentDetail.fromJson({
            'id': 1,
            'shipment_number': 'A',
            'status': 'completed',
          }).displayStatus,
          'Selesai',
        );
        expect(
          ShipmentDetail.fromJson({
            'id': 1,
            'shipment_number': 'A',
            'status': 'in_transit',
            'is_late': true,
          }).displayStatus,
          'Terlambat',
        );
      },
    );

    test('kemajuan dihitung dari tujuan bila server tidak mengirimnya', () {
      final json = sampleJson()..remove('progress');
      final d = ShipmentDetail.fromJson(json);

      expect(d.progressDone, 1);
      expect(d.progressTotal, 2);
      expect(d.progressPercent, 50);
    });
  });

  group('ShipmentDetailScreen', () {
    testWidgets('menampilkan ringkasan, informasi, tujuan, dan warehouse', (
      tester,
    ) async {
      await pumpDetail(
        tester,
        loader: (id) async => ShipmentDetail.fromJson(sampleJson()),
      );
      await tester.pumpAndSettle();

      for (final text in [
        'INV-20261209-0001',
        'Berjalan',
        '1 dari 2 tujuan selesai',
        '50%',
        'B 9648 CRU • Mitsubishi Canter',
        'Firmansyah • DRV-001',
        'Elektronik',
        '12 paket',
        '350,5 kg',
        '9 Des 2026, 15.00 WIB',
        '1. PT Satu Jaya',
        '2. PT Dua Mitra',
        'Tiba 9 Des 2026, 09.15 WIB',
        'Selesai 9 Des 2026, 09.40 WIB',
        'Warehouse Pusat',
        'Jl. Industri 1, Cikarang',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
    });

    testWidgets('menampilkan penanda memuat lalu isinya', (tester) async {
      final completer = Completer<ShipmentDetail>();
      await pumpDetail(tester, loader: (id) => completer.future);
      await tester.pump();

      expect(find.byKey(const Key('detail-loading')), findsOneWidget);

      completer.complete(ShipmentDetail.fromJson(sampleJson()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('detail-loading')), findsNothing);
      expect(find.byKey(const Key('detail-number')), findsOneWidget);
    });

    testWidgets('galat menampilkan pesan dan tombol coba lagi yang berfungsi', (
      tester,
    ) async {
      var calls = 0;

      await pumpDetail(
        tester,
        loader: (id) async {
          calls++;
          if (calls == 1) throw Exception('putus');
          return ShipmentDetail.fromJson(sampleJson());
        },
      );
      await tester.pumpAndSettle();

      expect(find.text('Terjadi kesalahan. Coba lagi.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('detail-retry')));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.byKey(const Key('detail-number')), findsOneWidget);
    });

    testWidgets('tanpa tujuan dan warehouse tetap tampil rapi', (tester) async {
      await pumpDetail(
        tester,
        loader: (id) async => ShipmentDetail.fromJson({
          'id': 1,
          'shipment_number': 'INV-KOSONG',
          'status': 'draft',
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('INV-KOSONG'), findsOneWidget);
      expect(find.text('Belum ada tujuan.'), findsOneWidget);
      expect(find.text('Warehouse'), findsNothing);
    });

    testWidgets(
      'tidak meluap di layar sempit dengan teks besar dan nama panjang',
      (tester) async {
        final json = sampleJson();
        (json['destinations'] as List).first['company_name'] = 'PT Nama Perusahaan Yang Sangat Panjang Sekali Untuk Menguji Tampilan Layar Sempit';

        for (final scale in const [1.0, 2.0]) {
          await tester.pumpWidget(const SizedBox());
          await pumpDetail(
            tester,
            loader: (id) async => ShipmentDetail.fromJson(json),
            size: const Size(320, 4000),
            textScale: scale,
          );
          await tester.pumpAndSettle();

          expect(
            tester.takeException(),
            isNull,
            reason: 'Meluap pada teks ${scale}x',
          );
        }
      },
    );
  });
}
