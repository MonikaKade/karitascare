import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/saved_address_card.dart';
import 'package:karitascare/features/patient/presentation/address_fields.dart';

void main() {
  testWidgets('Kartu alamat pada 390x844 dengan teks 200%', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var selected = false;
    var edits = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (context, update) => SavedAddressCard(
                  address: const PatientAddress(
                    'Rumah keluarga',
                    'Jalan Contoh 12',
                    0,
                    0,
                  ),
                  active: selected,
                  distanceText: '1.20 km dari RS',
                  onSelect: () => update(() => selected = true),
                  onEdit: () => edits++,
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit alamat'));
    expect(edits, 1);
    expect(selected, isFalse);
    await tester.tap(find.text('Rumah keluarga'));
    await tester.pumpAndSettle();
    expect(find.text('Alamat dipilih'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Alamat lama, validasi, simpan, edit dan reset wilayah', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(
      () => rootBundle.loadStructuredData<Map<String, dynamic>>(
        'assets/regions/indonesia.json',
        (raw) async => jsonDecode(raw) as Map<String, dynamic>,
      ),
    );
    final form = GlobalKey<FormState>();
    Future<AddressFieldsState> open(String? initial) async {
      final key = GlobalKey<AddressFieldsState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(initial == null ? 1 : 2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: form,
                child: AddressFields(key: key, initial: initial),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return key.currentState!;
    }

    Future<void> choose(int index, String value) async {
      final field = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>).at(index),
      );
      expect(field.items!.any((item) => item.value == value), isTrue);
      field.onChanged!(value);
      await tester.pumpAndSettle();
    }

    final old = await open('Jalan lama 10');
    expect(old.street.text, 'Jalan lama 10');
    final fields = await open(null);
    expect(form.currentState!.validate(), isFalse);
    await choose(0, 'Nusa Tenggara Timur');
    await choose(1, 'Kabupaten Sumba Barat Daya');
    await choose(2, 'Kota Tambolaka');
    await choose(3, 'Waitabula');
    fields.street.text = 'Jalan Contoh';
    fields.number.text = '12A';
    fields.landmark.text = 'Dekat taman';
    fields.postal.text = '872';
    expect(form.currentState!.validate(), isFalse);
    fields.postal.text = '87254';
    expect(form.currentState!.validate(), isTrue);
    final saved = fields.fullAddress;
    final edit = await open(saved);
    expect(edit.fullAddress, saved);
    expect(edit.district, 'Kota Tambolaka');
    await choose(0, 'Aceh');
    expect(edit.selected, ['Aceh', null, null, null]);
    expect(form.currentState!.validate(), isFalse);
    expect(edit.number.text, '12A');
  });
}
