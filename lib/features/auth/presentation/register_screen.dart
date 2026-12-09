import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../../../shared/widgets/app_form_fields.dart';
import '../data/patient_auth_service.dart';

/// Patient Registration screen (Nama lengkap, No. HP/WA, Email, Password,
/// Tanggal Lahir, Jenis Kelamin, and optional Nomor Rekam Medis RS `no_rm_rs`).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.authSession,
    this.authService = const PatientAuthService(),
  });

  final AuthSessionNotifier authSession;
  final PatientAuthService authService;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _noRmController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  DateTime? _birthDate;
  String _gender = 'L';
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _noRmController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final session = await widget.authService.registerPatient(
        fullName: _nameController.text,
        phoneNumber: _phoneController.text,
        email: _emailController.text,
        password: _passwordController.text,
        noRmRs: _noRmController.text,
        birthDate: _birthDate,
        gender: _gender,
      );
      if (!mounted) return;
      widget.authSession.setSession(session);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Daftar Akun Pasien')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.pagePaddingLarge,
            children: [
              Text(
                'Buat Akun Pasien & Keluarga',
                style: AppTextStyles.h2.copyWith(color: AppColors.primary),
              ),
              const SizedBox(height: 4),
              Text(
                'Lengkapi data diri untuk memesan layanan Home Care RS Karitas Weetabula.',
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: AppSpacing.md),
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              CustomTextField(
                controller: _nameController,
                label: 'Nama Lengkap',
                hint: 'Contoh: Maria Lende',
                prefixIcon: Icons.person_outline_rounded,
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if ((value?.trim() ?? '').length < 3) {
                    return 'Nama lengkap minimal 3 karakter';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              PhoneInputField(
                controller: _phoneController,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _emailController,
                label: 'Alamat Email',
                hint: 'nama@email.com',
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: (value) {
                  final v = value?.trim() ?? '';
                  if (v.isEmpty) return 'Email wajib diisi';
                  if (!v.contains('@') || !v.contains('.')) {
                    return 'Format email tidak valid';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              DateTimePickerField(
                label: 'Tanggal Lahir (Opsional)',
                hint: 'Pilih tanggal lahir',
                value: _birthDate,
                lastDate: DateTime.now(),
                onChanged: (dt) => setState(() => _birthDate = dt),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Jenis Kelamin',
                style: AppTextStyles.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Laki-laki')),
                      selected: _gender == 'L',
                      selectedColor: AppColors.accent,
                      labelStyle: AppTextStyles.bodyMedium.copyWith(
                        color: _gender == 'L'
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontWeight: _gender == 'L'
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                      onSelected: (_) => setState(() => _gender = 'L'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Perempuan')),
                      selected: _gender == 'P',
                      selectedColor: AppColors.accent,
                      labelStyle: AppTextStyles.bodyMedium.copyWith(
                        color: _gender == 'P'
                            ? AppColors.primary
                            : AppColors.textPrimary,
                        fontWeight: _gender == 'P'
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                      onSelected: (_) => setState(() => _gender = 'P'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _noRmController,
                label: 'Nomor Rekam Medis RS (No. RM) — Opsional',
                hint: 'Contoh: RM-001234',
                prefixIcon: Icons.badge_outlined,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 4),
              Text(
                'Kosongkan jika belum pernah berobat di RS Karitas Weetabula.',
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _passwordController,
                label: 'Kata Sandi',
                hint: 'Minimal 6 karakter',
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.next,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').length < 6) {
                    return 'Kata sandi minimal 6 karakter';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              CustomTextField(
                controller: _confirmPasswordController,
                label: 'Konfirmasi Kata Sandi',
                hint: 'Ulangi kata sandi',
                prefixIcon: Icons.lock_reset_rounded,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
                validator: (value) {
                  if (value != _passwordController.text) {
                    return 'Konfirmasi kata sandi tidak cocok';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Daftar Sekarang',
                isLoading: _isSubmitting,
                onPressed: _submit,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Sudah punya akun? ', style: AppTextStyles.caption),
                  TextButton(
                    onPressed: _isSubmitting ? null : () => context.pop(),
                    child: Text(
                      'Masuk',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
