import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme/app_theme.dart';
import '../../data/mock_data.dart';

/// Peta perjalanan: tujuan (dengan lingkaran radius validasi) dan posisi driver.
/// Garis di antaranya lurus, bukan rute jalan.
class TransitMap extends StatefulWidget {
  const TransitMap({
    super.key,
    required this.destination,
    this.driver,
    this.routePoints = const [],
    this.height = 320,
  });

  final Destination destination;
  final LatLng? driver;
  final List<LatLng> routePoints;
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

    final destinationChanged =
        oldWidget.destination.lat != widget.destination.lat ||
        oldWidget.destination.lng != widget.destination.lng;

    if (_ready && (firstDriverFix || firstRoute || destinationChanged)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fit();
      });
    }
  }

  void _fit() {
    final driver = widget.driver;

    final points = <LatLng>[
      ...widget.routePoints,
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
                if (widget.routePoints.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: widget.routePoints,
                        strokeWidth: 4,
                        color: AppColors.primary,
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
