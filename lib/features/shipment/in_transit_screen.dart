import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'dart:async';

import '../../data/repositories/shipment_repository.dart';
import '../../core/auth/app_services.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_widgets.dart';
import '../../data/mock_data.dart';
import '../../services/tracking_service.dart';
import '../validation/validation_screen.dart';
import 'transit_map.dart';
import '../shared/connection_banner.dart';

class InTransitScreen extends StatefulWidget {
  const InTransitScreen({super.key});

  @override
  State<InTransitScreen> createState() => _InTransitScreenState();
}

class _InTransitScreenState extends State<InTransitScreen> {
  bool _starting = false;
  String? _error;

  List<DriverLocationPoint> _routePoints = [];
  int? _lastLocationId;
  Timer? _locationRefreshTimer;
  bool _loadingRoute = false;

  // Rute jalan dari server (OpenRouteService lewat Laravel).
  List<RoadRoute> _roadRoutes = [];
  int _selectedRoute = 0;
  bool _loadingRoad = false;
  String? _roadError;
  LatLng? _roadFrom;
  LatLng? _roadTo;

  /// Dari status "loaded", perjalanan harus dimulai dulu di server.
  bool get _needsStart => FlowState.shipment?.status == 'loaded';

  @override
  void initState() {
    super.initState();

    if (_needsStart) {
      _start();
    } else {
      _loadRouteHistory();
      _loadRoadRoute();
    }

    _locationRefreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) {
        _loadRouteHistory();
        _loadRoadRoute();
      },
    );
  }

  @override
  void dispose() {
    _locationRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final current = FlowState.shipment;
    if (current == null) return;

    setState(() {
      _starting = true;
      _error = null;
    });

    try {
      // Offline: perjalanan dimulai secara lokal dan dikirim saat koneksi kembali.
      final outcome = await AppServices.I.outbox.start(current: current);
      FlowState.sync(outcome.shipment);

      // Ambil riwayat setelah ID pengiriman tersedia.
      await _loadRouteHistory(); // sekaligus memulai pelacakan lokasi
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _arrive() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ValidationScreen(
          kind: FlowState.toWarehouse
              ? ValidationKind.warehouse
              : ValidationKind.arrived,
        ),
      ),
    );
  }

  void _showDetail(Destination d) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              d.name,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(d.address, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 12),
            Text(
              'Koordinat: ${d.lat.toStringAsFixed(6)}, ${d.lng.toStringAsFixed(6)}',
            ),
            Text('Radius validasi: ${d.radius} m'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  static String _distanceText(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

  static String _clock(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  Destination get _currentDest => FlowState.toWarehouse
      ? (FlowState.warehouse ?? MockData.warehouse)
      : MockData.destinations[FlowState.destIndex.clamp(
          0,
          MockData.destinations.length - 1,
        )];

  /// Ambil rute jalan baru hanya bila perlu: belum ada, tujuan berganti,
  /// atau driver sudah bergeser jauh dari titik asal rute sebelumnya.
  Future<void> _loadRoadRoute() async {
    final shipmentId = FlowState.shipmentId;
    final fix = AppServices.I.tracking.latestFix;

    if (shipmentId == null || fix == null || _loadingRoad || _needsStart) {
      return;
    }

    final dest = _currentDest;
    final from = LatLng(fix.latitude, fix.longitude);
    final to = LatLng(dest.lat, dest.lng);

    final sameTarget =
        _roadTo != null &&
        _roadTo!.latitude == to.latitude &&
        _roadTo!.longitude == to.longitude;
    final movedMeters = _roadFrom == null
        ? double.infinity
        : haversineMeters(
            _roadFrom!.latitude,
            _roadFrom!.longitude,
            from.latitude,
            from.longitude,
          );

    if (_roadRoutes.isNotEmpty && sameTarget && movedMeters < 300) return;
    // Gagal sebelumnya: jangan menekan server/kuota, coba lagi bila sudah bergeser.
    if (_roadError != null && sameTarget && movedMeters < 300) return;

    _loadingRoad = true;

    try {
      final routes = await AppServices.I.shipments.route(
        shipmentId,
        fromLat: from.latitude,
        fromLng: from.longitude,
        toLat: to.latitude,
        toLng: to.longitude,
      );

      if (!mounted) return;

      setState(() {
        _roadRoutes = routes;
        _selectedRoute = 0;
        _roadFrom = from;
        _roadTo = to;
        _roadError = null;
      });
    } catch (e) {
      debugPrint('[Rute jalan] Gagal memuat: $e');
      if (!mounted) return;
      setState(() {
        _roadFrom = from;
        _roadTo = to;
        _roadError = 'Rute jalan belum tersedia. Menampilkan jejak GPS saja.';
      });
    } finally {
      _loadingRoad = false;
    }
  }

  static String _durationText(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes mnt';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h jam' : '$h jam $m mnt';
  }

  Widget _routeChoices() {
    if (_roadRoutes.isEmpty) {
      return _roadError == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _roadError!,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (var i = 0; i < _roadRoutes.length; i++)
            ChoiceChip(
              selected: i == _selectedRoute,
              onSelected: (_) => setState(() => _selectedRoute = i),
              label: Text(
                '${i == 0 ? 'Rekomendasi · ' : 'Alternatif · '}'
                '${_distanceText(_roadRoutes[i].distanceM)} · '
                '${_durationText(_roadRoutes[i].durationS)}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _loadRouteHistory() async {
    final shipmentId = FlowState.shipmentId;

    if (shipmentId == null || _loadingRoute) return;

    _loadingRoute = true;

    try {
      final page = await AppServices.I.shipments.locations(
        shipmentId,
        limit: 2000,
        afterId: _lastLocationId,
      );
      debugPrint(
        '[GPS history] Diterima: ${page.items.length} titik, '
        'hasMore: ${page.hasMore}, lastId: ${page.lastId}',
      );

      if (!mounted) return;

      if (page.items.isNotEmpty) {
        setState(() {
          _routePoints = [..._routePoints, ...page.items];
          _lastLocationId = page.lastId;
        });
      }
    } catch (e) {
      // Riwayat gagal dimuat tidak boleh menghentikan tracking GPS.
      debugPrint('[GPS history] Gagal memuat riwayat: $e');
    } finally {
      _loadingRoute = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dest = FlowState.toWarehouse
        ? (FlowState.warehouse ?? MockData.warehouse)
        : MockData.destinations[FlowState.destIndex.clamp(
            0,
            MockData.destinations.length - 1,
          )];
    final canArrive = !_starting && !_needsStart;

    return Scaffold(
      appBar: AppBar(title: const Text('Dalam Perjalanan')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const StepIndicator(active: 3),
                  const SizedBox(height: 16),
                  ConnectionBanner(onChanged: () {}),
                  if (_starting) ...[
                    _banner(
                      'Memulai perjalanan...',
                      const Color(0xFFE8F0FE),
                      AppColors.primary,
                      spinner: true,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_error != null) ...[
                    _banner(_error!, const Color(0xFFFDECEC), AppColors.danger),
                    TextButton(
                      onPressed: _start,
                      child: const Text('Coba lagi'),
                    ),
                    const SizedBox(height: 4),
                  ],
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tujuan Berikutnya',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on,
                              color: AppColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dest.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    dest.city,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FilledButton.tonal(
                              onPressed: () => _showDetail(dest),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.softBlue,
                                foregroundColor: AppColors.primary,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Lihat Detail'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListenableBuilder(
                    listenable: AppServices.I.tracking,
                    builder: (context, _) => _mapSection(dest),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: PrimaryButton(
                label: FlowState.toWarehouse
                    ? 'Tiba di Warehouse'
                    : 'Tiba di Lokasi',
                onPressed: canArrive ? _arrive : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mapSection(Destination dest) {
    final tracking = AppServices.I.tracking;
    final fix = tracking.latestFix;
    final driver = fix == null ? null : LatLng(fix.latitude, fix.longitude);
    final meters = fix == null
        ? null
        : haversineMeters(fix.latitude, fix.longitude, dest.lat, dest.lng);
    final eta = FlowState.shipment?.etaWib;
    final problem =
        tracking.status == TrackingStatus.offline ||
        tracking.status == TrackingStatus.blocked;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            TransitMap(
              destination: dest,
              driver: driver,
              routePoints: _routePoints
                  .map((point) => LatLng(point.latitude, point.longitude))
                  .toList(),
              roadRoutes: _roadRoutes,
              selectedRoute: _selectedRoute,
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Jarak ke tujuan',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                    Text(
                      meters == null
                          ? 'Mencari lokasi...'
                          : _distanceText(meters),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (eta != null)
                      Text(
                        'Estimasi tiba ${formatTime(eta)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(right: 12, top: 12, child: _trackingChip(tracking)),
          ],
        ),
        _routeChoices(),
        if (tracking.lastSentAt != null && !problem)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Lokasi terakhir terkirim ${_clock(tracking.lastSentAt!)}',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ),
        if (problem && tracking.message != null) ...[
          const SizedBox(height: 8),
          _banner(
            tracking.message!,
            tracking.status == TrackingStatus.blocked
                ? const Color(0xFFFDECEC)
                : const Color(0xFFFFF4DB),
            tracking.status == TrackingStatus.blocked
                ? AppColors.danger
                : const Color(0xFF8A5A00),
          ),
          if (tracking.status == TrackingStatus.blocked)
            TextButton(
              onPressed: tracking.retry,
              child: const Text('Coba lagi'),
            ),
        ],
      ],
    );
  }

  Widget _trackingChip(TrackingService t) {
    final (label, color, background, icon) = switch (t.status) {
      TrackingStatus.active => (
        'Tracking GPS aktif',
        AppColors.success,
        AppColors.softGreen,
        Icons.gps_fixed,
      ),
      TrackingStatus.starting => (
        'Menunggu sinyal GPS...',
        AppColors.primary,
        AppColors.softBlue,
        Icons.gps_not_fixed,
      ),
      TrackingStatus.offline => (
        'Offline, mencoba lagi',
        const Color(0xFF8A5A00),
        const Color(0xFFFFF4DB),
        Icons.cloud_off,
      ),
      TrackingStatus.blocked => (
        'GPS tidak tersedia',
        AppColors.danger,
        const Color(0xFFFDECEC),
        Icons.gps_off,
      ),
      TrackingStatus.stopped => (
        'Tracking nonaktif',
        AppColors.muted,
        Colors.white,
        Icons.gps_off,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _banner(
    String text,
    Color background,
    Color foreground, {
    bool spinner = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (spinner)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(Icons.error_outline, color: foreground, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: foreground,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
