import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../services/outbox/outbox_item.dart';

/// Pita status koneksi dan antrean. Tidak tampil bila semuanya normal.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key, this.onChanged});

  /// Dipanggil setelah antrean disinkronkan ulang dari server.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final services = AppServices.I;

    return ListenableBuilder(
      listenable: Listenable.merge([services.connection, services.outbox]),
      builder: (context, _) {
        final online = services.connection.online;
        final pending = services.outbox.pendingCount;
        final failed = services.outbox.failedCount;

        if (online && pending == 0 && failed == 0)
          return const SizedBox.shrink();

        final (
          String text,
          Color background,
          Color foreground,
          IconData icon,
        ) = failed > 0
            ? (
                '$failed data ditolak server. Ketuk untuk memeriksa.',
                const Color(0xFFFDECEC),
                AppColors.danger,
                Icons.error_outline,
              )
            : !online
            ? (
                pending > 0
                    ? 'Tidak ada koneksi. $pending data menunggu dikirim.'
                    : 'Tidak ada koneksi ke server.',
                const Color(0xFFFFF4DB),
                const Color(0xFF8A5A00),
                Icons.cloud_off,
              )
            : (
                '$pending data menunggu dikirim.',
                const Color(0xFFE8F0FE),
                AppColors.primary,
                Icons.cloud_upload_outlined,
              );

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: InkWell(
            onTap: (pending + failed) == 0 ? null : () => _open(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(icon, color: foreground, size: 20),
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
                  if ((pending + failed) > 0)
                    Text(
                      'Lihat',
                      style: TextStyle(
                        color: foreground,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _open(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _OutboxSheet(onChanged: onChanged),
    );
  }
}

class _OutboxSheet extends StatefulWidget {
  const _OutboxSheet({this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<_OutboxSheet> createState() => _OutboxSheetState();
}

class _OutboxSheetState extends State<_OutboxSheet> {
  String? _error;
  bool _busy = false;

  String _time(OutboxItem item) {
    final t = (item.capturedAt ?? item.createdAt).toUtc().add(
      const Duration(hours: 7),
    );
    return formatTime(t);
  }

  Future<void> _resync(int shipmentId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Muat ulang dari server?'),
        content: const Text(
          'Data yang belum terkirim untuk pengiriman ini akan dibuang, dan Anda '
          'melanjutkan dari status terakhir di server. Tahap yang dibuang harus diulang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Buang dan Muat Ulang'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await AppServices.I.outbox.resetShipment(shipmentId);
      if (!mounted) return;

      Navigator.of(context).pop(); // tutup daftar
      Navigator.of(context).popUntil((route) => route.isFirst);
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final outbox = AppServices.I.outbox;

    return ListenableBuilder(
      listenable: outbox,
      builder: (context, _) {
        final items = outbox.items;
        final failedShipment = items
            .where((i) => i.isFailed)
            .firstOrNull
            ?.shipmentId;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75,
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Data Menunggu Dikirim',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Dikirim berurutan. Bila satu ditolak server, yang berikutnya menunggu.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Semua data sudah terkirim.')),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [for (final item in items) _row(item)],
                      ),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (items.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: (_busy || outbox.isFlushing)
                                ? null
                                : () => failedShipment != null
                                      ? outbox.retryFailed()
                                      : outbox.flush(),
                            child: Text(
                              outbox.isFlushing
                                  ? 'Mengirim...'
                                  : 'Kirim Sekarang',
                            ),
                          ),
                        ),
                        if (failedShipment != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.danger,
                              ),
                              onPressed: _busy
                                  ? null
                                  : () => _resync(failedShipment),
                              child: const Text('Muat Ulang dari Server'),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(OutboxItem item) {
    final failed = item.isFailed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            failed ? Icons.error_outline : Icons.schedule,
            size: 20,
            color: failed ? AppColors.danger : AppColors.warning,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  failed
                      ? 'Ditolak: ${item.failure}'
                      : 'Diambil ${_time(item)} • menunggu'
                            '${item.attempts > 0 ? ' • ${item.attempts}x percobaan' : ''}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: failed ? AppColors.danger : AppColors.muted,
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
