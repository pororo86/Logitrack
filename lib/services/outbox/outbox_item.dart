/// Satu pekerjaan yang menunggu dikirim ke server.
class OutboxItem {
  OutboxItem({
    required this.id,
    required this.userId,
    required this.shipmentId,
    required this.kind,
    required this.createdAt,
    this.type,
    this.nextStep,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.capturedAt,
    this.photoPath,
    this.attempts = 0,
    this.failure,
  });

  /// Kode unik dari aplikasi. Dikirim sebagai client_uuid supaya aman diulang.
  final String id;
  final int userId;
  final int shipmentId;

  /// validation | start | complete
  final String kind;
  final DateTime createdAt;

  final String? type;
  final String? nextStep;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final DateTime? capturedAt;
  final String? photoPath;

  int attempts;

  /// Pesan penolakan server. null = masih menunggu.
  String? failure;

  bool get isFailed => failure != null;

  String get label {
    if (kind == 'start') return 'Mulai Perjalanan';
    if (kind == 'complete') return 'Selesaikan Pengiriman';

    return switch (type) {
      'ready_to_ship' => 'Validasi Siap Kirim',
      'loaded' => 'Validasi Selesai Muat',
      'arrived' => 'Validasi Tiba di Lokasi',
      'unloaded' => 'Validasi Selesai Bongkar',
      'departure' =>
        nextStep == 'warehouse'
            ? 'Berangkat ke Warehouse'
            : 'Berangkat ke Tujuan Berikutnya',
      'warehouse' => 'Validasi Tiba di Warehouse',
      _ => 'Validasi',
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'shipment_id': shipmentId,
    'kind': kind,
    'created_at': createdAt.toUtc().toIso8601String(),
    'type': type,
    'next_step': nextStep,
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'captured_at': capturedAt?.toUtc().toIso8601String(),
    'photo_path': photoPath,
    'attempts': attempts,
    'failure': failure,
  };

  factory OutboxItem.fromJson(Map<String, dynamic> j) => OutboxItem(
    id: j['id'] as String,
    userId: (j['user_id'] as num).toInt(),
    shipmentId: (j['shipment_id'] as num).toInt(),
    kind: j['kind'] as String,
    createdAt: DateTime.parse(j['created_at'] as String),
    type: j['type'] as String?,
    nextStep: j['next_step'] as String?,
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
    accuracy: (j['accuracy'] as num?)?.toDouble(),
    capturedAt: j['captured_at'] is String
        ? DateTime.tryParse(j['captured_at'] as String)
        : null,
    photoPath: j['photo_path'] as String?,
    attempts: (j['attempts'] as num?)?.toInt() ?? 0,
    failure: j['failure'] as String?,
  );
}
