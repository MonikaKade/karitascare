import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

String profileBirthDate(DateTime? value) {
  if (value == null) return 'Belum diisi';
  const months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  final date = value.toLocal();
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

class ProfilePanel extends StatelessWidget {
  const ProfilePanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      boxShadow: AppSpacing.softShadow,
    ),
    child: Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

class PatientProfileContent extends StatelessWidget {
  const PatientProfileContent({
    super.key,
    required this.name,
    required this.phone,
    required this.rm,
    required this.gender,
    required this.birth,
    required this.demo,
    this.emailVerified,
    required this.onEdit,
    required this.onAddresses,
    required this.onRecords,
    required this.onNotifications,
  });

  final String name, phone, rm, gender;
  final DateTime? birth;
  final bool demo;
  final bool? emailVerified;
  final VoidCallback onEdit, onAddresses, onRecords, onNotifications;

  String get _initials {
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.first.isEmpty) return '';
    return (words.first.characters.first +
            (words.length > 1 ? words.last.characters.first : ''))
        .toUpperCase();
  }

  Widget _header(String recordNumber) {
    final avatar = ExcludeSemantics(
      child: CircleAvatar(
        radius: 34,
        backgroundColor: AppColors.accent,
        child: _initials.isEmpty
            ? const Icon(
                Icons.person_outline,
                size: 32,
                color: AppColors.primary,
              )
            : Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _initials,
                    style: AppTextStyles.h1.copyWith(color: AppColors.primary),
                  ),
                ),
              ),
      ),
    );
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.trim().isEmpty ? 'Belum diisi' : name.trim(),
          style: AppTextStyles.headlineSmall.copyWith(color: AppColors.white),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'No. RM RS: $recordNumber',
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.background),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(20),
        boxShadow: AppSpacing.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              if (bounds.maxWidth < 280 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [avatar, const SizedBox(height: 12), identity],
                );
              }
              return Row(
                children: [
                  avatar,
                  const SizedBox(width: 16),
                  Expanded(child: identity),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.background,
              foregroundColor: AppColors.primary,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
              ),
              textStyle: AppTextStyles.titleMedium,
            ),
            icon: const Icon(Icons.edit_outlined, size: 20),
            label: Text(
              demo ? 'Edit profil demo' : 'Edit Profil',
              textAlign: TextAlign.center,
            ),
            onPressed: onEdit,
          ),
        ],
      ),
    );
  }

  Widget _info(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 21, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Text(value, style: AppTextStyles.titleMedium),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _menu(
    IconData icon,
    String label,
    String description,
    VoidCallback onTap,
  ) => InkWell(
    onTap: onTap,
    highlightColor: AppColors.surface,
    splashColor: AppColors.accent.withValues(alpha: .45),
    child: Padding(
      padding: AppSpacing.pagePadding,
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: AppColors.surface,
            child: Icon(icon, size: 22, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.titleMedium),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final number = rm.trim().isEmpty ? 'Belum terdaftar' : rm.trim();
    const divider = Divider(height: 1, color: AppColors.surface);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (demo) const SizedBox(height: AppSpacing.sm),
            _header(number),
            const SizedBox(height: AppSpacing.lg),
            const Text('Informasi pribadi', style: AppTextStyles.sectionTitle),
            const SizedBox(height: AppSpacing.sm),
            ProfilePanel(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    _info(
                      Icons.phone_outlined,
                      'Nomor HP',
                      phone.trim().isEmpty ? 'Belum diisi' : phone,
                    ),
                    divider,
                    if (!demo && emailVerified != null) ...[
                      _info(
                        emailVerified!
                            ? Icons.verified_user_outlined
                            : Icons.mark_email_unread_outlined,
                        'Verifikasi akun',
                        emailVerified!
                            ? 'Email terverifikasi'
                            : 'Email belum diverifikasi',
                      ),
                      divider,
                    ],
                    _info(
                      Icons.calendar_today_outlined,
                      'Tanggal lahir',
                      profileBirthDate(birth),
                    ),
                    divider,
                    _info(
                      Icons.person_outline_rounded,
                      'Jenis kelamin',
                      gender.isEmpty ? 'Tidak diisi' : gender,
                    ),
                    divider,
                    _info(Icons.badge_outlined, 'Nomor rekam medis', number),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            ProfilePanel(
              child: Column(
                children: [
                  _menu(
                    Icons.location_on_outlined,
                    'Alamat tersimpan',
                    'Kelola alamat kunjungan',
                    onAddresses,
                  ),
                  divider,
                  _menu(
                    Icons.folder_open_rounded,
                    'Rekam Medis & Hasil Lab',
                    'Lihat catatan dan hasil pemeriksaan',
                    onRecords,
                  ),
                  divider,
                  _menu(
                    Icons.notifications_none_rounded,
                    'Notifikasi',
                    'Lihat pembaruan pesanan dan layanan',
                    onNotifications,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}
