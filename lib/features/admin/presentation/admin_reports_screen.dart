import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

typedef PdfPrintCallback =
    Future<bool> Function({
      required String name,
      required Future<Uint8List> Function(PdfPageFormat format) onLayout,
    });

/// SIMRS-Ready report preview and CSV/PDF export screen for Admin Home Care.
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({
    super.key,
    required this.controller,
    this.printPdf,
  });

  final AdminController controller;
  final PdfPrintCallback? printPdf;

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  bool? _exportedFilter; // null = semua, false = belum, true = sudah
  DateTimeRange? _dateRange;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final completed = widget.controller.orders.where((o) {
          if (o.status != AdminOrderStatus.completed) return false;
          if (_exportedFilter != null &&
              o.isExportedToSimrs != _exportedFilter) {
            return false;
          }
          if (_dateRange != null) {
            final scheduled = o.scheduledAt;
            final start = DateTime(
              _dateRange!.start.year,
              _dateRange!.start.month,
              _dateRange!.start.day,
            );
            final end = DateTime(
              _dateRange!.end.year,
              _dateRange!.end.month,
              _dateRange!.end.day,
              23,
              59,
              59,
            );
            if (scheduled.isBefore(start) || scheduled.isAfter(end)) {
              return false;
            }
          }
          return true;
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
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.date_range_outlined, size: 18),
                      label: Text(
                        _dateRange == null
                            ? 'Filter Tanggal'
                            : '${_dateRange!.start.day.toString().padLeft(2, '0')}/${_dateRange!.start.month.toString().padLeft(2, '0')}/${_dateRange!.start.year} - '
                                  '${_dateRange!.end.day.toString().padLeft(2, '0')}/${_dateRange!.end.month.toString().padLeft(2, '0')}/${_dateRange!.end.year}',
                      ),
                      onPressed: () async {
                        final selected = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                          initialDateRange: _dateRange,
                        );
                        if (selected != null) {
                          setState(() => _dateRange = selected);
                        }
                      },
                    ),
                    if (_dateRange != null) ...[
                      const SizedBox(width: 8),
                      ActionChip(
                        label: const Text('Reset Tanggal'),
                        onPressed: () => setState(() => _dateRange = null),
                      ),
                    ],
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
    final pdfBytes = format == 'PDF'
        ? await widget.controller.generatePdfExport(rows)
        : null;
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          format == 'PDF' ? 'Ekspor SIMRS (PDF)' : 'Ekspor SIMRS ($format) Berhasil',
        ),
        content: SingleChildScrollView(
          child: Text(
            format == 'CSV'
                ? csvPreview
                : '${rows.length} rekap kunjungan & hasil lab siap dicetak ke PDF SIMRS.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: [
          if (format == 'CSV')
            TextButton.icon(
              onPressed: () async {
                try {
                  final fileName =
                      'rekap-simrs-${DateTime.now().millisecondsSinceEpoch}.csv';
                  final savedPath = await FilePicker.saveFile(
                    dialogTitle: 'Simpan Laporan CSV SIMRS',
                    fileName: fileName,
                    bytes: utf8.encode(csvPreview),
                  );
                  if (savedPath == null || !context.mounted) return;
                  widget.controller.markExportedToSimrs(
                    rows.map((r) => r.bookingId).toList(),
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Ekspor SIMRS (CSV) Berhasil'),
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'CSV berhasil dipratinjau, tetapi penyimpanan tidak tersedia.',
                        ),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.save_alt_outlined),
              label: const Text('Simpan CSV'),
            ),
          if (format == 'PDF')
            TextButton.icon(
              onPressed: () async {
                try {
                  final print =
                      widget.printPdf ??
                      ({
                        required String name,
                        required Future<Uint8List> Function(
                          PdfPageFormat format,
                        )
                        onLayout,
                      }) => Printing.layoutPdf(name: name, onLayout: onLayout);
                  final printed = await print(
                    name: 'laporan-simrs.pdf',
                    onLayout: (_) async => pdfBytes!,
                  );
                  if (!printed) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Ekspor PDF dibatalkan dan belum ditandai sebagai diekspor.'),
                        ),
                      );
                    }
                    return;
                  }
                  if (!context.mounted) return;
                  widget.controller.markExportedToSimrs(
                    rows.map((r) => r.bookingId).toList(),
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Ekspor SIMRS (PDF) Berhasil')),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'PDF gagal dicetak dan belum ditandai sebagai diekspor.',
                        ),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Buka / Cetak PDF'),
            ),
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
