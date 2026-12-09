import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../../../shared/widgets/app_form_fields.dart';
import '../data/patient_auth_service.dart';

enum _RecoveryMethod { email, phoneOtp }

/// Forgot Password screen supporting Email reset link and Phone OTP recovery.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    this.authService = const PatientAuthService(),
  });

  final PatientAuthService authService;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();

  _RecoveryMethod _method = _RecoveryMethod.email;
  bool _isSubmitting = false;
  bool _emailSent = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      if (_method == _RecoveryMethod.email) {
        await widget.authService.sendPasswordResetEmail(_emailController.text);
        if (!mounted) return;
        setState(() => _emailSent = true);
      } else {
        final result = await widget.authService.requestPhoneOtp(
          _phoneController.text,
        );
        if (!mounted) return;
        context.push(
          '/otp-verification',
          extra: {
            'phoneNumber': result.phoneNumber,
            'verificationId': result.verificationId,
            'isPasswordReset': true,
          },
        );
      }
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
      appBar: AppBar(title: const Text('Lupa Kata Sandi')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: AppSpacing.pagePaddingLarge,
            children: [
              const CircleAvatar(
                radius: 32,
                backgroundColor: AppColors.accent,
                child: Icon(
                  Icons.lock_reset_rounded,
                  size: 32,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Pulihkan Akses Akun',
                textAlign: TextAlign.center,
                style: AppTextStyles.h2.copyWith(color: AppColors.primary),
              ),
              const SizedBox(height: 6),
              Text(
                'Pilih metode pemulihan melalui email terdaftar atau verifikasi OTP nomor HP Anda.',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Via Email')),
                      selected: _method == _RecoveryMethod.email,
                      selectedColor: AppColors.accent,
                      onSelected: (_) => setState(() {
                        _method = _RecoveryMethod.email;
                        _emailSent = false;
                        _errorMessage = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('Via No. HP (OTP)')),
                      selected: _method == _RecoveryMethod.phoneOtp,
                      selectedColor: AppColors.accent,
                      onSelected: (_) => setState(() {
                        _method = _RecoveryMethod.phoneOtp;
                        _emailSent = false;
                        _errorMessage = null;
                      }),
                    ),
                  ),
                ],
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
              if (_emailSent) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tautan Reset Terkirim',
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Kami telah mengirimkan tautan pemulihan kata sandi ke ${_emailController.text.trim()}. Periksa kotak masuk atau folder spam Anda.',
                        style: AppTextStyles.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SecondaryButton(
                  label: 'Kembali ke Halaman Masuk',
                  onPressed: () => context.go('/login'),
                ),
              ] else ...[
                if (_method == _RecoveryMethod.email)
                  CustomTextField(
                    controller: _emailController,
                    label: 'Alamat Email Terdaftar',
                    hint: 'contoh@email.com',
                    prefixIcon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    validator: (value) {
                      final v = value?.trim() ?? '';
                      if (v.isEmpty) return 'Email wajib diisi';
                      if (!v.contains('@') || !v.contains('.')) {
                        return 'Format email tidak valid';
                      }
                      return null;
                    },
                  )
                else
                  PhoneInputField(controller: _phoneController),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: _method == _RecoveryMethod.email
                      ? 'Kirim Tautan Reset'
                      : 'Kirim Kode OTP',
                  isLoading: _isSubmitting,
                  onPressed: _submit,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
