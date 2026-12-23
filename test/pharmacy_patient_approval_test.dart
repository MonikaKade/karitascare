import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/pharmacist/data/pharmacist_repository.dart';
import 'package:karitascare/features/pharmacist/domain/pharmacy_models.dart';

class _ChangedOrderRepository extends MockPharmacistRepository {
  _ChangedOrderRepository(this.needsApproval);

  final bool needsApproval;

  @override
  Future<PharmacyApprovalProposal?> saveVerifiedBill(
    String bookingId,
    List<PharmacyItem> items,
  ) async => needsApproval
      ? const PharmacyApprovalProposal(
          id: 'proposal-1',
          version: 1,
          previousItems: [],
          proposedItems: [],
          previousPricing: {'grand_total': 0},
          proposedPricing: {'grand_total': 0},
        )
      : null;
}

void main() {
  test('proposal requires valid identity, version, items and totals', () {
    final proposal = PharmacyApprovalProposal.tryParse({
      'proposal_id': 'proposal-1',
      'proposal_version': 2,
      'previous_items': [
        {
          'item_id': 'catalog-1', 'item_name': 'Item A', 'quantity': 1,
          'unit': 'strip', 'unit_price': 10000, 'subtotal': 10000,
        },
      ],
      'proposed_items': [
        {
          'item_id': 'catalog-1', 'item_name': 'Item A', 'quantity': 2,
          'unit': 'strip', 'unit_price': 12000, 'subtotal': 24000,
        },
      ],
      'previous_pricing': {
        'service_subtotal': 10000, 'delivery_fee': 5000,
        'discount_amount': 0, 'grand_total': 15000,
      },
      'proposed_pricing': {
        'service_subtotal': 24000, 'delivery_fee': 5000,
        'discount_amount': 1000, 'grand_total': 28000,
      },
    });
    expect(proposal?.id, 'proposal-1');
    expect(proposal?.version, 2);
    expect(proposal?.proposedTotal, 28000);
    expect(
      PharmacyApprovalProposal.isCurrentPending(
        {
          'proposal_id': 'proposal-1',
          'proposal_version': 2,
          'status': 'pending_patient_approval',
        },
        'proposal-1',
        2,
      ),
      isTrue,
    );
    expect(
      PharmacyApprovalProposal.isCurrentPending(
        {
          'proposal_id': 'proposal-2',
          'proposal_version': 3,
          'status': 'pending_patient_approval',
        },
        'proposal-1',
        2,
      ),
      isFalse,
    );
    expect(PharmacyApprovalProposal.nextVersion(2), 3);

    expect(
      PharmacyApprovalProposal.tryParse({
        'proposal_id': 'broken',
        'proposal_version': 1,
        'previous_items': 'wrong-type',
      }),
      isNull,
    );
  });

  test('Farmasi menerima booking awal untuk verifikasi', () {
    final controller = PharmacistController();
    addTearDown(controller.dispose);
    expect(controller.findById('bk-farm-1')?.status,
        PharmacyOrderStatus.pendingVerification);
  });

  test('perubahan item/harga menunggu persetujuan pasien', () async {
    final controller = PharmacistController(
      repository: _ChangedOrderRepository(true),
    );
    addTearDown(controller.dispose);

    await controller.verifyAndSendBill('bk-farm-1', const [
      PharmacyItem(
        itemId: 'catalog-item',
        itemName: 'Item katalog',
        quantity: 2,
        unit: 'strip',
        unitPrice: 12000,
      ),
    ]);

    expect(controller.findById('bk-farm-1')?.status,
        PharmacyOrderStatus.pendingPatientApproval);
  });

  test('pesanan tanpa perubahan harga dapat lanjut ke menunggu pembayaran', () async {
    final controller = PharmacistController(
      repository: _ChangedOrderRepository(false),
    );
    addTearDown(controller.dispose);

    await controller.verifyAndSendBill('bk-farm-1', const []);

    expect(controller.findById('bk-farm-1')?.status,
        PharmacyOrderStatus.waitingPayment);
  });
}
