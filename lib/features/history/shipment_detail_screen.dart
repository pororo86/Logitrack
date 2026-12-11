import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/wib_format.dart';
import '../../data/models/shipment_detail_model.dart';

typedef ShipmentDetailLoader = Future<ShipmentDetail> Function(int id);

/// Detail pengiriman (hanya baca): ringkasan, informasi, tujuan, dan warehouse.
class ShipmentDetailScreen extends StatefulWidget {
  const ShipmentDetailScreen({
    super.key,
    required this.id,
    required this.number,
    this.loader,
  });

  final int id;
  final String number;

  /// Untuk pengujian: pengganti pemanggilan server.
  final ShipmentDetailLoader? loader;

  @override
  State<ShipmentDetailScreen> createState() => _ShipmentDetailScreenState();
}

class _ShipmentDetailScreenState extends State<ShipmentDetailScreen> {
  ShipmentDetail? _detail;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final loader = widget.loader ?? AppServices.I.shipments.detail;
      final result = await loader(widget.id);
      if (!mounted) return;
      setState(() => _detail = result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Pengiriman'),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AppColors.text,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.text,
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            key: const Key('detail-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: _children(),
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
    ),
  );

  List<Widget> _children() {
    final d = _detail;

    if (d == null) {
      if (_loading) {
        return const [
          SizedBox(height: 120),
          Center(child: CircularProgressIndicator(key: Key('detail-loading'))),
        ];
      }

      return [
        const SizedBox(height: 40),
        _Card(
          child: Column(
            children: [
              const Icon(
                Icons.error_outline,
                color: AppColors.danger,
                size: 36,
              ),
              const SizedBox(height: 12),
              const Text(
                'Gagal memuat detail pengiriman',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _error ?? 'Terjadi kesalahan. Coba lagi.',
                key: const Key('detail-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                key: const Key('detail-retry'),
                onPressed: _load,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      ];
    }

    return [
      if (_error != null)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.softRed,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _error!,
            style: const TextStyle(
              color: AppColors.danger,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      _HeaderCard(d),
      _section('Informasi Pengiriman'),
      _InfoCard(d),
      _section('Tujuan Pengiriman'),
      _DestinationsCard(d),
      if (d.warehouseName != null) ...[
        _section('Warehouse'),
        _WarehouseCard(d),
      ],
    ];
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE3ECF7)),
      ),
      child: child,
    );
  }
}

(Color, Color) _chipColors(String label) {
  switch (label.toLowerCase()) {
    case 'selesai':
      return (const Color(0xFF15803D), const Color(0xFFE4F3EC));
    case 'berjalan':
      return (AppColors.primary, const Color(0xFFE3EEFF));
    case 'terlambat':
      return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
    case 'gagal':
      return (AppColors.danger, AppColors.softRed);
    default:
      return (AppColors.muted, const Color(0xFFEEF2F7));
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _chipColors(label);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard(this.d);

  final ShipmentDetail d;

  @override
  Widget build(BuildContext context) {
    final percent = d.progressPercent.clamp(0, 100).toInt();

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  d.number,
                  key: const Key('detail-number'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _StatusChip(label: d.displayStatus),
            ],
          ),
          if (d.createdAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Dibuat ${wibDate(d.createdAt)}',
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFE6EEF9),
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${d.progressDone} dari ${d.progressTotal} tujuan selesai',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ),
              Text(
                '$percent%',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard(this.d);

  final ShipmentDetail d;

  static String _kg(double v) {
    final text = v == v.roundToDouble()
        ? v.toInt().toString()
        : v.toStringAsFixed(1);
    return '${text.replaceAll('.', ',')} kg';
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = [
      d.vehiclePlate,
      d.vehicleType,
    ].whereType<String>().join(' • ');
    final driver = [d.driverName, d.driverCode].whereType<String>().join(' • ');

    final rows = <(String, String)>[
      if (vehicle.isNotEmpty) ('Kendaraan', vehicle),
      if (driver.isNotEmpty) ('Driver', driver),
      if (d.cargoType != null) ('Jenis muatan', d.cargoType!),
      if (d.packageCount != null) ('Jumlah paket', '${d.packageCount} paket'),
      if (d.totalWeightKg != null) ('Berat total', _kg(d.totalWeightKg!)),
      if (d.etaAt != null) ('Estimasi tiba', wibDateTime(d.etaAt)),
      if (d.startTime != null) ('Mulai perjalanan', wibDateTime(d.startTime)),
      if (d.completedAt != null) ('Selesai', wibDateTime(d.completedAt)),
      ('Kembali ke warehouse', d.returnToWarehouse ? 'Ya' : 'Tidak'),
    ];

    return _Card(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFEDF2F9)),
            _InfoRow(rows[i].$1, rows[i].$2),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DestinationsCard extends StatelessWidget {
  const _DestinationsCard(this.d);

  final ShipmentDetail d;

  @override
  Widget build(BuildContext context) {
    if (d.destinations.isEmpty) {
      return const _Card(
        child: Text(
          'Belum ada tujuan.',
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }

    final active =
        d.displayStatus == 'Berjalan' || d.displayStatus == 'Terlambat';
    final current = active
        ? d.destinations.indexWhere((x) => !x.isDone && !x.isSkipped)
        : -1;

    return _Card(
      child: Column(
        children: [
          for (var i = 0; i < d.destinations.length; i++)
            _DestinationTile(
              item: d.destinations[i],
              isLast: i == d.destinations.length - 1,
              isCurrent: i == current,
            ),
        ],
      ),
    );
  }
}

class _DestinationTile extends StatelessWidget {
  const _DestinationTile({
    required this.item,
    required this.isLast,
    required this.isCurrent,
  });

  final DestinationDetail item;
  final bool isLast;
  final bool isCurrent;

  Widget _marker() {
    if (item.isDone) {
      return const Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 24);
    }
    if (item.isSkipped) {
      return const Icon(
        Icons.remove_circle_outline,
        color: AppColors.muted,
        size: 24,
      );
    }
    if (isCurrent || item.status == 'arrived') {
      return const Icon(
        Icons.radio_button_checked,
        color: AppColors.primary,
        size: 24,
      );
    }
    return const Icon(
      Icons.radio_button_unchecked,
      color: AppColors.muted,
      size: 24,
    );
  }

  String get _label {
    if (item.statusLabel.isNotEmpty) return item.statusLabel;
    switch (item.status) {
      case 'completed':
        return 'Selesai';
      case 'arrived':
        return 'Tiba';
      case 'skipped':
        return 'Dilewati';
      default:
        return 'Menunggu';
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = [item.address, item.city].whereType<String>().join(', ');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                _marker(),
                if (!isLast)
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 2,
                        color: const Color(0xFFE1E9F4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: Text(
                          '${item.sequence}. ${item.name}',
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      _StatusChip(label: _label),
                    ],
                  ),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      place,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                  if (item.arrivalTime != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Tiba ${wibDateTime(item.arrivalTime)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  if (item.completedAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Selesai ${wibDateTime(item.completedAt)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WarehouseCard extends StatelessWidget {
  const _WarehouseCard(this.d);

  final ShipmentDetail d;

  @override
  Widget build(BuildContext context) {
    final place = [
      d.warehouseAddress,
      d.warehouseCity,
    ].whereType<String>().join(', ');

    return _Card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.softBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.warehouse_outlined,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.warehouseName!,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                if (place.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    place,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  d.returnToWarehouse
                      ? 'Kendaraan kembali ke warehouse setelah tujuan terakhir.'
                      : 'Pengiriman selesai di tujuan terakhir.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
