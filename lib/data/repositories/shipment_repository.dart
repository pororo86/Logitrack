import '../../core/network/api_client.dart';
import '../models/shipment_model.dart';
import '../models/user_model.dart';
import '../models/report_model.dart';
import '../models/shipment_detail_model.dart';

import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';

class AvailableShipments {
  const AvailableShipments({required this.items, required this.hasActive});

  final List<ShipmentModel> items;

  /// Driver ini masih punya pengiriman aktif (tidak boleh mengambil/membuat lagi).
  final bool hasActive;
}

class ShipmentPage {
  const ShipmentPage({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  final List<ShipmentModel> items;
  final int currentPage;
  final int lastPage;
  final int total;

  bool get hasMore => currentPage < lastPage;
}

class LocationAck {
  const LocationAck({
    required this.stored,
    this.reason,
    this.intervalSeconds = 10,
  });

  /// false = titik diabaikan server (akurasi buruk, terlalu sering, diam, dst.). Bukan galat.
  final bool stored;
  final String? reason;
  final int intervalSeconds;
}

class DriverLocationPoint {
  const DriverLocationPoint({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.recordedAt,
  });

  final int id;
  final double latitude;
  final double longitude;
  final DateTime? recordedAt;

  factory DriverLocationPoint.fromJson(Map<String, dynamic> json) {
    return DriverLocationPoint(
      id: (json['id'] as num).toInt(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      recordedAt: json['recorded_at'] == null
          ? null
          : DateTime.tryParse(json['recorded_at'].toString()),
    );
  }
}

class LocationHistoryPage {
  const LocationHistoryPage({
    required this.items,
    required this.hasMore,
    this.lastId,
  });

  final List<DriverLocationPoint> items;
  final bool hasMore;
  final int? lastId;
}

/// Satu rute jalan dari server (mengikuti jalan raya, bukan garis lurus).
class RoadRoute {
  const RoadRoute({
    required this.distanceM,
    required this.durationS,
    required this.recommended,
    required this.points,
  });

  final double distanceM;
  final double durationS;
  final bool recommended;
  final List<LatLng> points;

  factory RoadRoute.fromJson(Map<String, dynamic> json) {
    final raw = (json['points'] as List?) ?? const [];

    return RoadRoute(
      distanceM: (json['distance_m'] as num).toDouble(),
      durationS: (json['duration_s'] as num).toDouble(),
      recommended: json['recommended'] == true,
      points: [
        for (final p in raw)
          LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
      ],
    );
  }
}

class ShipmentRepository {
  ShipmentRepository(this._api);

  final ApiClient _api;

  Future<AvailableShipments> available({String? search}) async {
    final data = await _api.get(
      '/shipments/available',
      query: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    return AvailableShipments(
      items: _list(data['items'], ShipmentModel.fromJson),
      hasActive: data['has_active'] == true,
    );
  }

  Future<List<CompanyModel>> companies({String? search}) async {
    final data = await _api.get(
      '/companies',
      query: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    return _list(data['items'], CompanyModel.fromJson);
  }

  Future<List<VehicleInfo>> vehicles() async {
    final data = await _api.get('/vehicles');
    return _list(data['items'], VehicleInfo.fromJson);
  }

  /// Pengiriman aktif milik driver, atau null.
  Future<ShipmentModel?> active() async {
    final data = await _api.get('/shipments/active');
    final raw = data['shipment'];
    return raw is Map
        ? ShipmentModel.fromJson(Map<String, dynamic>.from(raw))
        : null;
  }

  /// Riwayat. displayStatus: Selesai / Berjalan / Terlambat / Gagal (null atau "Semua" = semua).
  Future<ShipmentPage> list({
    String? displayStatus,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    final data = await _api.get(
      '/shipments',
      query: {
        'page': page,
        'per_page': perPage,
        if (displayStatus != null && displayStatus != 'Semua')
          'display_status': displayStatus,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );

    final meta = data['meta'] is Map ? data['meta'] as Map : const {};
    return ShipmentPage(
      items: _list(data['items'], ShipmentModel.fromJson),
      currentPage: (meta['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? 0,
    );
  }

  Future<ReportSummary> summary({int days = 30}) async {
    final data = await _api.get('/reports/summary', query: {'days': days});
    return ReportSummary.fromJson(data);
  }

  Future<ShipmentModel> show(int id) async =>
      ShipmentModel.fromJson(await _api.get('/shipments/$id'));

  Future<ShipmentDetail> detail(int id) async =>
      ShipmentDetail.fromJson(await _api.get('/shipments/$id'));

  /// Mengambil riwayat titik GPS untuk breadcrumb perjalanan.
  Future<LocationHistoryPage> locations(
    int shipmentId, {
    int limit = 2000,
    int? afterId,
  }) async {
    final data = await _api.get(
      '/shipments/$shipmentId/locations',
      query: {'limit': limit, if (afterId != null) 'after_id': afterId},
    );

    return LocationHistoryPage(
      items: _list(data['items'], DriverLocationPoint.fromJson),
      hasMore: data['has_more'] == true,
      lastId: (data['last_id'] as num?)?.toInt(),
    );
  }

  /// Rute jalan dari posisi driver ke tujuan. Urut tercepat; indeks 0 = rekomendasi.
  Future<List<RoadRoute>> route(
    int shipmentId, {
    required double toLat,
    required double toLng,
    double? fromLat,
    double? fromLng,
  }) async {
    final data = await _api.get(
      '/shipments/$shipmentId/route',
      query: {
        'to_lat': toLat,
        'to_lng': toLng,
        if (fromLat != null && fromLng != null) ...{
          'from_lat': fromLat,
          'from_lng': fromLng,
        },
      },
    );

    return _list(data['routes'], RoadRoute.fromJson);
  }

  /// loaded -> in_transit. Aman dipanggil ulang saat sudah berjalan.
  Future<ShipmentModel> start(int id) async =>
      ShipmentModel.fromJson(await _api.post('/shipments/$id/start'));

  /// unloaded -> completed (selesai tanpa kembali ke warehouse).
  Future<ShipmentModel> complete(int id) async =>
      ShipmentModel.fromJson(await _api.post('/shipments/$id/complete'));

  /// Satu bukti = foto + GPS dalam satu permintaan. Server yang memutuskan
  /// valid atau tidaknya dan mengubah status.
  /// Satu bukti = foto + GPS dalam satu permintaan. Server yang memutuskan
  /// valid atau tidaknya dan mengubah status. [clientId] membuat pengiriman ulang
  /// aman (server tidak mencatat dua kali). [queued] = berasal dari antrean offline.
  Future<ValidationResult> submitValidation({
    required int shipmentId,
    required String type,
    required double latitude,
    required double longitude,
    required double accuracy,
    required DateTime capturedAt,
    required String photoPath,
    String? nextStep,
    String? clientId,
    bool queued = false,
  }) async {
    final form = FormData.fromMap({
      'validation_type': type,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'accuracy': accuracy.toString(),
      'captured_at': capturedAt.toUtc().toIso8601String(),
      if (nextStep != null) 'next_step': nextStep,
      if (clientId != null) 'client_uuid': clientId,
      if (queued) 'queued': '1',
      'photo': await MultipartFile.fromFile(photoPath, filename: 'photo.jpg'),
    });

    final data = await _api.post(
      '/shipments/$shipmentId/validations',
      data: form,
      timeout: const Duration(seconds: 90),
    );
    return ValidationResult.fromJson(data);
  }

  /// Mengambil pengiriman buatan admin lewat nomornya.
  Future<ShipmentModel> claim({required String number, int? vehicleId}) async {
    final data = await _api.post(
      '/shipments/claim',
      data: {'shipment_number': number, 'vehicle_id': ?vehicleId},
    );
    return ShipmentModel.fromJson(data);
  }

  /// Membuat pengiriman baru (di luar daftar admin).
  Future<ShipmentModel> create({
    int? vehicleId,
    String? companyName,
    required List<Map<String, dynamic>> destinations,
  }) async {
    final data = await _api.post(
      '/shipments',
      data: {
        'vehicle_id': ?vehicleId,
        if (companyName != null && companyName.isNotEmpty)
          'company_name': companyName,
        'destinations': destinations,
      },
    );
    return ShipmentModel.fromJson(data);
  }

  /// Tujuan dari daftar perusahaan Laravel: koordinat dan radius diambil server.
  static Map<String, dynamic> companyDestination(int companyId) => {
    'company_id': companyId,
  };

  /// Tujuan di luar daftar: titik yang dipilih di peta.
  static Map<String, dynamic> manualDestination({
    required String name,
    String? address,
    String? city,
    required double lat,
    required double lng,
    required int radius,
  }) => {
    'company_name': name,
    if (address != null && address.isNotEmpty && address != '-')
      'address': address,
    if (city != null && city.isNotEmpty && city != '-') 'city': city,
    'latitude': lat,
    'longitude': lng,
    'validation_radius': radius,
  };

  static List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) {
    if (raw is! List) return <T>[];
    return raw
        .whereType<Map>()
        .map((e) => parse(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Server memilih sendiri pengiriman yang sedang berjalan milik driver ini.
  Future<LocationAck> sendLocation({
    required double latitude,
    required double longitude,
    required double accuracy,
    double? speed,
    double? heading,
    required DateTime recordedAt,
  }) async {
    final data = await _api.post(
      '/driver/location',
      timeout: const Duration(seconds: 15),
      data: {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'speed': ?speed,
        'heading': ?heading,
        'recorded_at': recordedAt.toUtc().toIso8601String(),
      },
    );

    return LocationAck(
      stored: data['stored'] == true,
      reason: data['reason'] as String?,
      intervalSeconds: (data['interval_seconds'] as num?)?.toInt() ?? 10,
    );
  }
}
