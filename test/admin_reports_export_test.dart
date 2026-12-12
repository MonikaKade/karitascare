import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/admin/domain/admin_models.dart';
import 'package:karitascare/features/staff/domain/staff_models.dart';

void main() {
  AdminOrder buildRow() => AdminOrder(
    bookingId: 'booking-export-1',
    bookingNumber: 'BOOK,001',
    patientName: 'Pasien "Unicode" é',
    noRmRs: 'RM-001',
    categoryId: 'lab',
    categoryName: 'Home, Lab',
    packageName: 'Paket "A"\nPrioritas',
    simrsServiceCode: 'SIMRS-LAB-001',
    scheduledAt: DateTime(2026, 12, 12, 9, 30),
    status: AdminOrderStatus.completed,
    isPrescriptionVerified: true,
    paymentMethod: PaymentMethod.qris,
    paymentStatus: PaymentStatus.paid,
    grandTotal: 250000,
    clinicalSummary: 'Catatan, "penting"\nbaris kedua',
    icdNotes: 'Z00.0',
    vitalSigns: const {'systolic': 120, 'diastolic': 80},
    isExportedToSimrs: false,
  );

  test(
    'CSV escapes commas, quotes, and newlines while preserving all columns',
    () {
      final controller = AdminController();

      final csv = controller.generateCsvExport([buildRow()]);

      expect(
        csv,
        contains(
          '"BOOK,001","RM-001","SIMRS-LAB-001","Z00.0",'
          '"Pasien ""Unicode"" é","Home, Lab","Paket ""A""\nPrioritas",'
          '"2026-12-12 09:30","Selesai","false","250000",'
          '"Catatan, ""penting""\nbaris kedua","{""systolic"":120,""diastolic"":80}"',
        ),
      );

      final header = csv.split('\n').first;
      expect(header.split(','), hasLength(13));
      expect(header, contains('patient_name'));
      expect(header, contains('clinical_notes'));
      expect(header, contains('vital_signs'));
      expect(csv, contains('""systolic"":120,""diastolic"":80'));
    },
  );

  test('CSV content can be encoded as UTF-8 without losing Unicode data', () {
    final controller = AdminController();
    final csv = controller.generateCsvExport([buildRow()]);

    final decoded = utf8.decode(utf8.encode(csv));

    expect(decoded, contains('Pasien ""Unicode"" é'));
  });

  test('markExportedToSimrs updates only matching local booking rows', () {
    final controller = AdminController();

    controller.markExportedToSimrs(['adm-ord-3']);

    expect(controller.findOrderById('adm-ord-3')?.isExportedToSimrs, isTrue);
    expect(controller.findOrderById('adm-ord-4')?.isExportedToSimrs, isTrue);
  });
}
