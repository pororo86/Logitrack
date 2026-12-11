/// Detail satu pengiriman (GET /api/shipments/{id}). Dibaca longgar: bagian yang tidak ada tidak membuat gagal.

int _int(Object? v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

String? _str(Object? v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

DateTime? _dt(Object? v) => v is String ? DateTime.tryParse(v) : null;

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

Map<String, dynamic>? _map(Object? v) => v is Map<String, dynamic> ? v : null;

class DestinationDetail {
  const DestinationDetail({
    required this.id,
    required this.sequence,
    required this.name,
    required this.status,
    this.statusLabel = '',
    this.city,
    this.address,
    this.arrivalTime,
    this.completedAt,
  });

  final int id;
  final int sequence;
  final String name;

  /// pending | arrived | completed | skipped
  final String status;
  final String statusLabel;
  final String? city;
  final String? address;
  final DateTime? arrivalTime;
  final DateTime? completedAt;

  bool get isDone => status == 'completed';
  bool get isSkipped => status == 'skipped';

  factory DestinationDetail.fromJson(Map<String, dynamic> j) {
    final st = j['status'];
    final statusMap = _map(st);

    return DestinationDetail(
      id: _int(j['id']),
      sequence: _int(j['sequence']),
      name:
          _str(j['company_name']) ??
          _str(j['name']) ??
          _str(j['destination_name']) ??
          'Tujuan',
      status: statusMap != null
          ? (_str(statusMap['value']) ?? 'pending')
          : (_str(st) ?? 'pending'),
      statusLabel: statusMap != null ? (_str(statusMap['label']) ?? '') : '',
      city: _str(j['city']),
      address: _str(j['address']),
      arrivalTime: _dt(j['arrival_time']),
      completedAt: _dt(j['completed_at']),
    );
  }
}

class ShipmentDetail {
  const ShipmentDetail({
    required this.id,
    required this.number,
    required this.status,
    required this.statusLabel,
    required this.displayStatus,
    required this.isLate,
    required this.returnToWarehouse,
    required this.destinations,
    required this.progressDone,
    required this.progressTotal,
    required this.progressPercent,
    this.cargoType,
    this.packageCount,
    this.totalWeightKg,
    this.etaAt,
    this.startTime,
    this.completedAt,
    this.createdAt,
    this.driverName,
    this.driverCode,
    this.vehiclePlate,
    this.vehicleType,
    this.warehouseName,
    this.warehouseAddress,
    this.warehouseCity,
  });

  final int id;
  final String number;
  final String status;
  final String statusLabel;

  /// Selesai | Berjalan | Terlambat | Gagal | Menunggu
  final String displayStatus;
  final bool isLate;
  final bool returnToWarehouse;
  final String? cargoType;
  final int? packageCount;
  final double? totalWeightKg;
  final DateTime? etaAt;
  final DateTime? startTime;
  final DateTime? completedAt;
  final DateTime? createdAt;
  final String? driverName;
  final String? driverCode;
  final String? vehiclePlate;
  final String? vehicleType;
  final String? warehouseName;
  final String? warehouseAddress;
  final String? warehouseCity;
  final List<DestinationDetail> destinations;
  final int progressDone;
  final int progressTotal;
  final int progressPercent;

  static String _derive(String status, bool late) {
    if (status == 'completed') return 'Selesai';
    if (status == 'cancelled' || status == 'failed') return 'Gagal';
    if (late) return 'Terlambat';
    if (status == 'draft' || status == 'assigned') return 'Menunggu';
    return 'Berjalan';
  }

  factory ShipmentDetail.fromJson(Map<String, dynamic> j) {
    final st = j['status'];
    final statusMap = _map(st);
    final status = statusMap != null
        ? (_str(statusMap['value']) ?? '')
        : (_str(st) ?? '');
    final statusLabel = statusMap != null
        ? (_str(statusMap['label']) ?? '')
        : '';
    final late = j['is_late'] == true;

    final ds = j['display_status'];
    final dsMap = _map(ds);
    final display =
        (dsMap != null ? _str(dsMap['label']) : _str(ds)) ??
        _derive(status, late);

    final destinations = [
      for (final d
          in (j['destinations'] is List ? j['destinations'] as List : const []))
        if (d is Map<String, dynamic>) DestinationDetail.fromJson(d),
    ]..sort((a, b) => a.sequence.compareTo(b.sequence));

    final progress = _map(j['progress']);
    final done = progress != null
        ? _int(progress['done'])
        : destinations.where((d) => d.isDone).length;
    final total = progress != null && _int(progress['total']) > 0
        ? _int(progress['total'])
        : destinations.length;
    final percent = progress != null && progress['percent'] != null
        ? _int(progress['percent'])
        : (total == 0 ? 0 : (done * 100 / total).round());

    final driver = _map(j['driver']);
    final driverUser = driver == null ? null : _map(driver['user']);
    final vehicle = _map(j['vehicle']);
    final warehouse = _map(j['warehouse']);

    return ShipmentDetail(
      id: _int(j['id']),
      number: _str(j['shipment_number']) ?? _str(j['number']) ?? '-',
      status: status,
      statusLabel: statusLabel,
      displayStatus: display,
      isLate: late,
      returnToWarehouse: j['return_to_warehouse'] == true,
      cargoType: _str(j['cargo_type']),
      packageCount: j['package_count'] == null
          ? null
          : _int(j['package_count']),
      totalWeightKg: _num(j['total_weight_kg']),
      etaAt: _dt(j['eta_at']),
      startTime: _dt(j['start_time']),
      completedAt: _dt(j['completed_at']),
      createdAt: _dt(j['created_at']),
      driverName: driver == null
          ? null
          : (_str(driver['name']) ?? _str(driverUser?['name'])),
      driverCode: driver == null
          ? null
          : (_str(driver['driver_code']) ?? _str(driver['code'])),
      vehiclePlate: vehicle == null ? null : _str(vehicle['plate_number']),
      vehicleType: vehicle == null ? null : _str(vehicle['type']),
      warehouseName: warehouse == null ? null : _str(warehouse['name']),
      warehouseAddress: warehouse == null ? null : _str(warehouse['address']),
      warehouseCity: warehouse == null ? null : _str(warehouse['city']),
      destinations: destinations,
      progressDone: done,
      progressTotal: total,
      progressPercent: percent,
    );
  }
}
