import 'package:flutter_test/flutter_test.dart';

import 'package:karitascare/features/auth/data/patient_auth_service.dart';
import 'package:karitascare/features/patient/data/patient_portal_repository.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/patient_notifications.dart';
import 'package:karitascare/features/patient/presentation/pharmacy_summary.dart';

void main() {
  group('Patient location, radius & shipping fee calculations', () {
    test(
      'distanceKm returns ~0 for same coordinates and positive for Tambolaka offset',
      () {
        const rsLat = -9.4281;
        const rsLng = 119.2403;
        expect(distanceKm(rsLat, rsLng, rsLat, rsLng), closeTo(0, 0.001));

        final dist = distanceKm(rsLat, rsLng, -9.4461, 119.2403);
        expect(dist, closeTo(2.0, 0.2));
        expect(isWithinServiceRadius(dist, 15.0), isTrue);
        expect(isWithinServiceRadius(15.1, 15.0), isFalse);
      },
    );

    test('shippingCost uses ceil(distance) * pharmacyRatePerKm', () {
      expect(shippingCost(0.1, 3000), 3000);
      expect(shippingCost(2.0, 3000), 6000);
      expect(shippingCost(2.15, 3000), 9000);
      expect(shippingCost(14.8, 3000), 45000);
    });
  });

  group('Booking helpers', () {
    test('generateBookingNumber formats KHC-YYYYMMDD-XXX', () {
      final dt = DateTime(2026, 3, 15, 9, 30);
      expect(generateBookingNumber(dt, sequenceSuffix: 7), 'KHC-20260315-007');
      expect(
        generateBookingNumber(dt, sequenceSuffix: 123),
        'KHC-20260315-123',
      );
    });

    test('resolvePharmacyPatientType maps package IDs accurately', () {
      expect(resolvePharmacyPatientType('pkg-far-otc'), 'otc');
      expect(resolvePharmacyPatientType('otc'), 'otc');
      expect(resolvePharmacyPatientType('pkg-far-prb'), 'prb_kronis');
      expect(resolvePharmacyPatientType('prb'), 'prb_kronis');
      expect(resolvePharmacyPatientType('pkg-far-umum'), 'umum');
    });
  });

  group('Promo validation & discount calculation', () {
    final now = DateTime(2026, 6, 15, 10, 0);
    final percentagePromo = PatientPromo(
      id: 'promo-1',
      code: 'SEHAT10',
      title: 'Diskon 10%',
      discountType: 'percentage',
      discountValue: 10,
      maxDiscountAmount: 15000,
      minTransaction: 100000,
      applicableCategories: const ['keperawatan', 'fisioterapi'],
      quota: 50,
      usedCount: 10,
      validFrom: DateTime(2026, 6, 1),
      validUntil: DateTime(2026, 6, 30),
      isActive: true,
    );

    final fixedPromo = PatientPromo(
      id: 'promo-2',
      code: 'HEMAT20K',
      title: 'Potongan Rp 20.000',
      discountType: 'fixed_amount',
      discountValue: 20000,
      minTransaction: 80000,
      applicableCategories: const ['all'],
      quota: 10,
      usedCount: 10, // exhausted
      validFrom: DateTime(2026, 6, 1),
      validUntil: DateTime(2026, 6, 30),
      isActive: true,
    );

    test('checks active status, quota, and date range', () {
      expect(percentagePromo.isCurrentlyValid(now), isTrue);
      expect(percentagePromo.isCurrentlyValid(DateTime(2026, 5, 31)), isFalse);
      expect(percentagePromo.isCurrentlyValid(DateTime(2026, 7, 1)), isFalse);
      expect(fixedPromo.isCurrentlyValid(now), isFalse);
    });

    test('checks category & minTransaction and caps percentage discount', () {
      expect(percentagePromo.isEligibleFor(90000, 'keperawatan'), isFalse);
      expect(percentagePromo.isEligibleFor(100000, 'lab'), isFalse);
      expect(percentagePromo.isEligibleFor(100000, 'keperawatan'), isTrue);

      // 10% of 100.000 = 10.000 (< max 15.000)
      expect(percentagePromo.computeDiscount(100000, 'keperawatan'), 10000);
      // 10% of 200.000 = 20.000, capped at 15.000
      expect(percentagePromo.computeDiscount(200000, 'fisioterapi'), 15000);
    });
  });

  group('PatientAuthService phone normalization', () {
    const authService = PatientAuthService();

    test('normalizes Indonesian phone formats to +62', () {
      expect(
        authService.normalizeIndonesianPhone('081234567890'),
        '+6281234567890',
      );
      expect(
        authService.normalizeIndonesianPhone('6281234567890'),
        '+6281234567890',
      );
      expect(
        authService.normalizeIndonesianPhone('+62812-3456-7890'),
        '+6281234567890',
      );
    });
  });

  group('Deterministic payment payload & status rules', () {
    test(
      'pharmacy estimate pricing and item payload preserve catalog values',
      () {
        const item = PharmacyLine(
          'Item katalog',
          'strip',
          2,
          price: 12000,
          subtotal: 24000,
          itemId: 'catalog-1',
        );
        expect(
          PatientPortalRepository.pharmacyItemPayload(item, item.itemId),
          containsPair('item_id', 'catalog-1'),
        );
        expect(
          PatientPortalRepository.pharmacyItemPayload(item, item.itemId),
          containsPair('subtotal', 24000),
        );
        expect(
          PatientPortalRepository.pharmacyPricingPayload(
            subtotal: 24000,
            deliveryFee: 8000,
            discount: 2000,
            estimateAvailable: true,
          ),
          allOf(
            containsPair('service_subtotal', 24000),
            containsPair('delivery_fee', 8000),
            containsPair('discount_amount', 2000),
            containsPair('grand_total', 30000),
            containsPair('estimated_total_available', true),
          ),
        );
      },
    );

    test(
      'pharmacy payment requires waiting_payment and no unresolved proposal',
      () {
        for (final status in [
          'pending_verification',
          'pending_patient_approval',
          'patient_rejected_change',
        ]) {
          expect(
            PatientPortalRepository.canPayBooking(
              status: status,
              approvalStatus: 'pending_patient_approval',
            ),
            isFalse,
          );
        }
        expect(
          PatientPortalRepository.canPayBooking(status: 'waiting_payment'),
          isTrue,
        );
      },
    );

    test('COD payment starts unpaid with null collector and paid_at', () {
      final payload = PatientPortalRepository.buildPaymentPayload(
        bookingId: 'booking-123',
        patientUid: 'patient-abc',
        method: 'COD',
        amount: 150000,
        createdAt: 'server-ts',
      );

      expect(payload['booking_id'], 'booking-123');
      expect(payload['patient_uid'], 'patient-abc');
      expect(payload['method'], 'cod');
      expect(payload['amount'], 150000);
      expect(payload['status'], 'unpaid');
      expect(payload['qris_proof_url'], isNull);
      expect(payload['collected_by_uid'], isNull);
      expect(payload['paid_at'], isNull);
    });

    test(
      'QRIS without proof starts unpaid, with proof starts pending_verification',
      () {
        final withoutProof = PatientPortalRepository.buildPaymentPayload(
          bookingId: 'booking-456',
          patientUid: 'patient-abc',
          method: 'qris',
          amount: 200000,
          createdAt: 'server-ts',
        );
        expect(withoutProof['method'], 'qris');
        expect(withoutProof['status'], 'unpaid');

        final withProof = PatientPortalRepository.buildPaymentPayload(
          bookingId: 'booking-456',
          patientUid: 'patient-abc',
          method: 'QRIS',
          amount: 200000,
          qrisProofUrl: 'https://example.com/proof.jpg',
          createdAt: 'server-ts',
        );
        expect(withProof['method'], 'qris');
        expect(withProof['status'], 'pending_verification');
        expect(withProof['qris_proof_url'], 'https://example.com/proof.jpg');
      },
    );
  });

  group('Patient notification inbox for pharmacy confirmation', () {
    test('populates inbox on initial actionable bill and alerts on transition', () {
      final inbox = PatientNotificationInbox('patient-1');

      final initialAlerts = inbox.syncFromBookings(
        [
          {
            '_id': 'b-1',
            'patient_uid': 'patient-1',
            'package_name': 'Obat OTC',
            'status': 'pending_verification',
          },
          {
            '_id': 'b-2',
            'patient_uid': 'patient-1',
            'package_name': 'Resep Umum',
            'status': 'waiting_payment',
            'pricing': {'grand_total': 45000},
          },
        ],
        labelForStatus: bookingLabel,
        formatTotal: rupiah,
      );

      expect(initialAlerts, isEmpty);
      expect(inbox.notices.value.containsKey('b-1'), isFalse);
      expect(
        inbox.notices.value['b-2'],
        contains('sudah dikonfirmasi Farmasi'),
      );

      final transitionAlerts = inbox.syncFromBookings(
        [
          {
            '_id': 'b-1',
            'patient_uid': 'patient-1',
            'package_name': 'Obat OTC',
            'status': 'waiting_payment',
            'pricing': {'grand_total': 25000},
          },
        ],
        labelForStatus: bookingLabel,
        formatTotal: rupiah,
      );

      expect(transitionAlerts, hasLength(1));
      expect(transitionAlerts.first, contains('Obat OTC'));
      expect(transitionAlerts.first, contains('sudah dikonfirmasi Farmasi'));
      expect(inbox.notices.value['b-1'], transitionAlerts.first);

      inbox.dispose();
    });
  });
}
