import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Real-time monitoring list of all bookings for Admin Home Care.
class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  String _query = '';
  AdminOrderStatus? _statusFilter;
  String? _categoryFilter;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final filtered = widget.controller.orders.where((o) {
          final matchesStatus =
              _statusFilter == null || o.status == _statusFilter;
          final matchesCategory =
              _categoryFilter == null || o.categoryId == _categoryFilter;
          final q = _query.trim().toLowerCase();
          final matchesQuery =
              q.isEmpty ||
              o.bookingNumber.toLowerCase().contains(q) ||
              o.patientName.toLowerCase().contains(q);
          return matchesStatus && matchesCategory && matchesQuery;
        }).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('Monitoring Pesanan')),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Cari nomor pesanan atau nama pasien...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _StatusFilterChip(
                      label: 'Semua',
                      selected: _statusFilter == null,
                      onTap: () => setState(() => _statusFilter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final st in [
                      AdminOrderStatus.pendingVerification,
                      AdminOrderStatus.assigned,
                      AdminOrderStatus.completed,
                    ]) ...[
                      _StatusFilterChip(
                        label: st.label,
                        selected: _statusFilter == st,
                        onTap: () => setState(() => _statusFilter = st),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Row(
                  children: [
                    for (final entry in const [
                      (null, 'Semua Layanan'),
                      ('keperawatan', 'Keperawatan'),
                      ('fisioterapi', 'Fisioterapi'),
                      ('farmasi', 'Farmasi'),
                      ('lab', 'Home Lab'),
                    ]) ...[
                      _StatusFilterChip(
                        label: entry.$2,
                        selected: _categoryFilter == entry.$1,
                        onTap: () => setState(() => _categoryFilter = entry.$1),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.search_off_rounded,
                        title: 'Tidak ada pesanan ditemukan',
                        subtitle: 'Ubah kata kunci pencarian atau filter status/layanan.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final order = filtered[index];
                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.all(16),
                              onTap: () => context.push(
                                '/admin/orders/${order.bookingId}',
                              ),
                              title: Text(
                                '${order.packageName} • ${order.patientName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${order.bookingNumber} • ${order.categoryName}',
                              ),
                              trailing: StatusBadge(
                                label: order.status.label,
                                tone: order.status == AdminOrderStatus.completed
                                    ? BadgeTone.success
                                    : order.status ==
                                          AdminOrderStatus.cancelled
                                    ? BadgeTone.error
                                    : BadgeTone.primary,
                              ),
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

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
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
