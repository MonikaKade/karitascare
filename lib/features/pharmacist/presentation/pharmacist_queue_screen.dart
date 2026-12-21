import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/pharmacist_repository.dart';
import '../domain/pharmacy_models.dart';

/// Antrean pesanan Home Farmasi dengan filter status operasional.
class PharmacistQueueScreen extends StatefulWidget {
  const PharmacistQueueScreen({super.key, required this.controller});

  final PharmacistController controller;

  @override
  State<PharmacistQueueScreen> createState() => _PharmacistQueueScreenState();
}

class _PharmacistQueueScreenState extends State<PharmacistQueueScreen> {
  PharmacyOrderStatus? _selectedFilter =
      PharmacyOrderStatus.pendingVerification;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final filtered = widget.controller.allOrders.where((o) {
          if (_selectedFilter == null) {
            return o.status != PharmacyOrderStatus.completed &&
                o.status != PharmacyOrderStatus.cancelled &&
                o.status != PharmacyOrderStatus.patientRejectedChange;
          }
          return o.status == _selectedFilter;
        }).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('Antrean Resep Farmasi')),
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    _FilterChip(
                      label: 'Perlu Verifikasi',
                      selected:
                          _selectedFilter ==
                          PharmacyOrderStatus.pendingVerification,
                      onTap: () => setState(
                        () => _selectedFilter =
                            PharmacyOrderStatus.pendingVerification,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Menunggu Pembayaran',
                      selected:
                          _selectedFilter == PharmacyOrderStatus.waitingPayment,
                      onTap: () => setState(
                        () => _selectedFilter =
                            PharmacyOrderStatus.waitingPayment,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Menunggu Persetujuan Pasien',
                      selected:
                          _selectedFilter ==
                          PharmacyOrderStatus.pendingPatientApproval,
                      onTap: () => setState(
                        () => _selectedFilter =
                            PharmacyOrderStatus.pendingPatientApproval,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Siap Dikemas',
                      selected:
                          _selectedFilter == PharmacyOrderStatus.readyToPack,
                      onTap: () => setState(
                        () => _selectedFilter = PharmacyOrderStatus.readyToPack,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Semua Aktif',
                      selected: _selectedFilter == null,
                      onTap: () => setState(() => _selectedFilter = null),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text('Tidak ada pesanan pada filter ini.'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final order = filtered[index];
                          return _PharmacyOrderCard(
                            order: order,
                            onTap: () => context.push(
                              '/pharmacist/orders/${order.bookingId}',
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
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

class _PharmacyOrderCard extends StatelessWidget {
  const _PharmacyOrderCard({required this.order, required this.onTap});

  final PharmacyOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = switch (order.status) {
      PharmacyOrderStatus.pendingVerification => BadgeTone.pending,
      PharmacyOrderStatus.pendingPatientApproval => BadgeTone.pending,
      PharmacyOrderStatus.waitingPayment => BadgeTone.warning,
      PharmacyOrderStatus.readyToPack => BadgeTone.primary,
      PharmacyOrderStatus.searchingCourier ||
      PharmacyOrderStatus.onDelivery => BadgeTone.warning,
      PharmacyOrderStatus.completed => BadgeTone.success,
      PharmacyOrderStatus.cancelled => BadgeTone.error,
      PharmacyOrderStatus.patientRejectedChange => BadgeTone.error,
    };

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      order.bookingNumber,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(label: order.status.label, tone: tone),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                order.patientName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${order.patientType.label} • ${order.distanceFromRsKm} km',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Text(
                order.fullAddress,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
