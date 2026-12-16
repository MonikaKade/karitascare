import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/patient_models.dart';

class SavedAddressCard extends StatelessWidget {
  const SavedAddressCard({
    super.key,
    required this.address,
    required this.active,
    required this.distanceText,
    required this.onSelect,
    required this.onEdit,
    this.onDelete,
  });

  final PatientAddress address;
  final bool active;
  final String distanceText;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    final radius = BorderRadius.circular(AppSpacing.radiusCard);
    return AnimatedContainer(
      duration: duration,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.white,
        borderRadius: radius,
        boxShadow: AppSpacing.softShadow,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard - 1.5),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              selected: active,
              button: true,
              child: InkWell(
                onTap: onSelect,
                child: Padding(
                  padding: AppSpacing.pagePadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: active
                                ? AppColors.primary
                                : AppColors.surface,
                            foregroundColor: active
                                ? AppColors.white
                                : AppColors.primary,
                            child: const Icon(Icons.location_on_outlined),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              address.label,
                              style: AppTextStyles.sectionTitle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(address.fullAddress, style: AppTextStyles.bodyLarge),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        distanceText,
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      AnimatedSize(
                        duration: duration,
                        alignment: Alignment.topLeft,
                        child: active
                            ? Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.sm,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.primary,
                                      size: 20,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        'Alamat dipilih',
                                        style: AppTextStyles.bodyMedium
                                            .copyWith(
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: AppColors.surface,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.xxs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        label: const Text('Edit alamat'),
                      ),
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      tooltip: 'Hapus alamat',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      color: AppColors.error,
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
