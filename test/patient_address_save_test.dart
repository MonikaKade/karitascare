import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/theme/app_colors.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/address_save_button.dart';
import 'package:karitascare/shared/widgets/design_system.dart';

void main() {
  for (final editing in [false, true]) {
    testWidgets(editing ? 'Edit alamat' : 'Tambah alamat', (tester) async {
      var pending = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: AddressSaveButton(
                        editing: editing,
                        validate: () =>
                            const PatientAddress('Rumah', 'Jalan', 0, 0),
                        onSave: (_) {
                          calls++;
                          return pending.future;
                        },
                      ),
                    ),
                  ),
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      final button = find.byType(PrimaryButton);
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<PrimaryButton>(button).isLoading, isTrue);
      expect(tester.widget<PrimaryButton>(button).onPressed, isNull);
      expect(find.byType(SnackBar), findsNothing);
      expect(calls, 1);
      pending.completeError(Exception());
      await tester.pumpAndSettle();
      SnackBar snack() => tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack().backgroundColor, AppColors.error);
      expect(snack().duration, const Duration(seconds: 3));
      expect(find.textContaining('berhasil'), findsNothing);
      pending = Completer<void>();
      await tester.tap(button);
      await tester.pump();
      pending.complete();
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(button, findsNothing);
      expect(snack().backgroundColor, AppColors.success);
      expect(snack().duration, const Duration(seconds: 3));
      expect(
        find.text(
          editing ? 'Alamat berhasil diperbarui!' : 'Alamat berhasil disimpan!',
        ),
        findsOneWidget,
      );
    });
  }
}
