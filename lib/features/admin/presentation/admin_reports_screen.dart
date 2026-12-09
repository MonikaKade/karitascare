import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// SIMRS-Ready report preview and CSV/PDF export screen for Admin Home Care.
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  bool? _exportedFilter; // null = semua, false = belum, true = sudah

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final completed = widget.controller.orders.where((o) {
          if (o.status != AdminOrderStatus.completed) return false;
          if (_exportedFilter == null) return true;
          return o.isExportedToSimrs == _exportedFilter;
        }).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('Laporan SIMRS')),
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    _FilterPill(
                      label: 'Semua Selesai',
                      selected: _exportedFilter == null,
                      onTap: () => setState(() => _exportedFilter = null),
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: 'Belum Diekspor',
                      selected: _exportedFilter == false,
                      onTap: () => setState(() => _exportedFilter = false),
                    ),
                    const SizedBox(width: 8),
                    _FilterPill(
                      label: 'Sudah Diekspor',
                      selected: _exportedFilter == true,
                      onTap: () => setState(() => _exportedFilter = true),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: completed.isEmpty
                    ? const Center(
                        child: Text('Tidak ada data kunjungan selesai.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: completed.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final row = completed[index];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${row.bookingNumber} • ${row.simrsServiceCode}',
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      StatusBadge(
                                        label: row.isExportedToSimrs
                                            ? 'Sudah Ekspor'
                                            : 'Belum Ekspor',
                                        tone: row.isExportedToSimrs
                                            ? BadgeTone.success
                                            : BadgeTone.pending,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${row.patientName} (No. RM: ${row.noRmRs ?? "-"})',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(row.packageName),
                                  if (row.clinicalSummary != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      row.clinicalSummary!,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: completed.isEmpty
                            ? null
                            : () => _export(context, completed, 'CSV'),
                        icon: const Icon(Icons.table_chart_outlined),
                        label: const Text('Export CSV'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: completed.isEmpty
                            ? null
                            : () => _export(context, completed, 'PDF'),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Export PDF'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _export(
    BuildContext context,
    List<AdminOrder> rows,
    String format,
  ) async {
    final csvPreview = widget.controller.generateCsvExport(rows);
    widget.controller.markExportedToSimrs(rows.map((r) => r.bookingId).toList());

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ekspor SIMRS ($format) Berhasil'),
        content: SingleChildScrollView(
          child: Text(
            format == 'CSV'
                ? csvPreview
                : '${rows.length} rekap kunjungan & hasil lab siap dicetak ke PDF SIMRS.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      labelStyle: TextStyle(
        color: selected ? AppColors.white : AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => onTap(),
    );
  }
}
