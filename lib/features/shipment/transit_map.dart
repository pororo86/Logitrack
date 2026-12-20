import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_theme.dart';
import '../../data/mock_data.dart';
import '../../data/repositories/shipment_repository.dart';

/// Peta perjalanan: tujuan (dengan lingkaran radius validasi) dan posisi driver.
/// Rute jalan (dari server) digambar tebal; rute alternatif abu-abu; jejak GPS driver tipis.
class TransitMap extends StatefulWidget {
  const TransitMap({
    super.key,
    required this.destination,
    this.driver,
    this.routePoints = const [],
    this.roadRoutes = const [],
    this.selectedRoute = 0,
    this.height = 320,
  });

  final Destination destination;
  final LatLng? driver;
  /// Jejak GPS yang sudah dilalui driver.
  final List<LatLng> routePoints;

  /// Rute jalan ke tujuan; [selectedRoute] = yang ditebalkan.
  final List<RoadRoute> roadRoutes;
  final int selectedRoute;
  final double height;

  @override
  State<TransitMap> createState() => _TransitMapState();
}

class _TransitMapState extends State<TransitMap> {
  final _controller = MapController();
  bool _ready = false;
  bool _fittedWithDriver = false;
  bool _fittedWithRoute = false;

  LatLng get _dest => LatLng(widget.destination.lat, widget.destination.lng);

  @override
  void didUpdateWidget(covariant TransitMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    final firstDriverFix = widget.driver != null && !_fittedWithDriver;

    final firstRoute =
        widget.routePoints.length >= 2 &&
        oldWidget.routePoints.length < 2 &&
        !_fittedWithRoute;

    final firstRoad = widget.roadRoutes.isNotEmpty && oldWidget.roadRoutes.isEmpty;
    final roadChosen = widget.roadRoutes.isNotEmpty &&
        oldWidget.selectedRoute != widget.selectedRoute;

    final destinationChanged =
        oldWidget.destination.lat != widget.destination.lat ||
        oldWidget.destination.lng != widget.destination.lng;

    if (_ready &&
        (firstDriverFix || firstRoute || firstRoad || roadChosen || destinationChanged)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit();
      });
    }
  }

  void _fit() {
    final driver = widget.driver;

    final road = widget.roadRoutes.isEmpty
        ? const <LatLng>[]
        : widget.roadRoutes[widget.selectedRoute.clamp(
            0,
            widget.roadRoutes.length - 1,
          )].points;

    final points = <LatLng>[
      ...(road.isNotEmpty ? road : widget.routePoints),
      if (driver != null) driver,
      _dest,
    ];

    if (points.length < 2) {
      _controller.move(_dest, 15);
      return;
    }

    if (driver != null) {
      _fittedWithDriver = true;
    }

    if (widget.routePoints.length >= 2) {
      _fittedWithRoute = true;
    }

    _controller.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(56),
        maxZoom: 17,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = widget.driver;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: _dest,
                initialZoom: 15,
                onMapReady: () {
                  _ready = true;
                  _fit();
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.gcmrlogistic',
                ),
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _dest,
                      radius: widget.destination.radius.toDouble(),
                      useRadiusInMeter: true,
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderColor: AppColors.primary,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                PolylineLayer(
                  polylines: [
                    // Jejak GPS yang sudah dilalui (tipis).
                    if (widget.routePoints.length >= 2)
                      Polyline(
                        points: widget.routePoints,
                        strokeWidth: 3,
                        color: AppColors.primary.withValues(alpha: 0.35),
                      ),
                    // Rute alternatif (abu-abu), lalu rute terpilih di atasnya.
                    for (var i = 0; i < widget.roadRoutes.length; i++)
                      if (i != widget.selectedRoute)
                        Polyline(
                          points: widget.roadRoutes[i].points,
                          strokeWidth: 5,
                          color: Colors.grey.withValues(alpha: 0.7),
                        ),
                    if (widget.roadRoutes.isNotEmpty)
                      Polyline(
                        points: widget
                            .roadRoutes[widget.selectedRoute.clamp(
                              0,
                              widget.roadRoutes.length - 1,
                            )]
                            .points,
                        strokeWidth: 6,
                        color: AppColors.primary,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                      ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _dest,
                      width: 44,
                      height: 44,
                      alignment: Alignment.topCenter,
                      child: const Icon(
                        Icons.location_on,
                        color: AppColors.danger,
                        size: 44,
                      ),
                    ),
                    if (driver != null)
                      Marker(
                        point: driver,
                        width: 26,
                        height: 26,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
            Positioned(
              right: 10,
              bottom: 28,
              child: FloatingActionButton.small(
                heroTag: 'transit_recenter',
                backgroundColor: Colors.white,
                onPressed: _ready ? _fit : null,
                child: const Icon(
                  Icons.center_focus_strong,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
