import '../../data/models/shipment_model.dart';

/// Perkiraan status pengiriman setelah sebuah pekerjaan, TANPA menunggu server.
/// Hanya dipakai agar driver bisa lanjut bekerja saat offline. Begitu server
/// menjawab, data server menggantikan perkiraan ini. Server tetap memeriksa ulang
/// semuanya; bila hasilnya berbeda, item antrean ditandai ditolak.
class ShipmentProjection {
  static const _closed = {'completed', 'skipped'};

  static const _labels = {
    'draft': 'Menunggu Mobile',
    'assigned': 'Ditugaskan',
    'ready_for_loading': 'Siap Muat',
    'loading': 'Memuat',
    'loaded': 'Selesai Muat',
    'in_transit': 'Dalam Perjalanan',
    'arrived': 'Tiba',
    'unloading': 'Membongkar',
    'unloaded': 'Selesai Bongkar',
    'next_destination': 'Tujuan Berikutnya',
    'warehouse': 'Ke Warehouse',
    'completed': 'Terkirim',
    'cancelled': 'Dibatalkan',
  };

  static ShipmentModel apply(
    ShipmentModel s, {
    required String kind,
    String? type,
    String? nextStep,
  }) {
    switch (kind) {
      case 'start':
        return s.status == 'loaded' ? _with(s, 'in_transit') : s;
      case 'complete':
        return _with(s, 'completed');
      case 'validation':
        return _validation(s, type ?? '', nextStep);
    }
    return s;
  }

  static ShipmentModel _validation(
    ShipmentModel s,
    String type,
    String? nextStep,
  ) {
    switch (type) {
      case 'ready_to_ship':
        return _with(s, 'ready_for_loading');
      case 'loaded':
        return _with(s, 'loaded');
      case 'arrived':
        return _with(
          s,
          'arrived',
          destinations: _setCurrent(s.destinations, 'arrived'),
        );
      case 'unloaded':
        final dests = _setCurrent(s.destinations, 'completed');
        final more = dests.any((d) => !_closed.contains(d.status));
        return _with(
          s,
          more ? 'next_destination' : 'unloaded',
          destinations: dests,
        );
      case 'departure':
        if (nextStep == 'warehouse') {
          final dests = s.destinations
              .map(
                (d) => _closed.contains(d.status)
                    ? d
                    : d.copyWith(status: 'skipped'),
              )
              .toList();
          return _with(s, 'warehouse', destinations: dests);
        }
        return _with(s, 'in_transit');
      case 'warehouse':
        return _with(s, 'completed');
    }
    return s;
  }

  /// Tujuan aktif = urutan terkecil yang belum selesai/dilewati.
  static List<DestinationModel> _setCurrent(
    List<DestinationModel> list,
    String status,
  ) {
    final index = list.indexWhere((d) => !_closed.contains(d.status));
    if (index < 0) return list;

    return [
      for (var i = 0; i < list.length; i++)
        if (i == index) list[i].copyWith(status: status) else list[i],
    ];
  }

  static ShipmentModel _with(
    ShipmentModel s,
    String status, {
    List<DestinationModel>? destinations,
  }) {
    final dests = destinations ?? s.destinations;
    final closed = dests.where((d) => _closed.contains(d.status)).length;
    final next = _next(status);
    final now = DateTime.now().toUtc();

    return s.copyWith(
      status: status,
      statusLabel: _labels[status] ?? status,
      displayStatus: _display(status, s.isLate),
      uiStep: _step(status),
      nextAction: next,
      clearNextAction: next == null,
      destinations: dests,
      progressPercent: dests.isEmpty
          ? 0
          : (closed * 100 / dests.length).round(),
      startTime: status == 'in_transit' ? (s.startTime ?? now) : null,
      completedAt: status == 'completed' ? now : null,
    );
  }

  static String _display(String status, bool late) {
    if (status == 'completed') return 'Selesai';
    if (status == 'cancelled') return 'Gagal';
    return late ? 'Terlambat' : 'Berjalan';
  }

  static int _step(String status) => switch (status) {
    'draft' || 'assigned' || 'ready_for_loading' => 1,
    'loading' || 'loaded' => 2,
    'in_transit' || 'arrived' => 3,
    _ => 4,
  };

  static String? _next(String status) => switch (status) {
    'draft' => 'claim',
    'assigned' => 'ready_to_ship',
    'ready_for_loading' || 'loading' => 'loaded',
    'loaded' => 'start',
    'in_transit' => 'arrived',
    'arrived' || 'unloading' => 'unloaded',
    'unloaded' || 'next_destination' => 'choose_next',
    'warehouse' => 'warehouse',
    _ => null,
  };
}
