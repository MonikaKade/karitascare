import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/config/app_config.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../../../shared/widgets/app_form_fields.dart';
import '../data/patient_auth_service.dart';

enum _LoginMode { email, phoneOtp }

/// Patient Login screen (Email/Password & Phone OTP) + collapsible Demo Role switcher.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authSession,
    this.authService = const PatientAuthService(),
  });

  final AuthSessionNotifier authSession;
  final PatientAuthService authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _phoneFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();

  _LoginMode _mode = _LoginMode.email;
  bool _obscurePassword = true;
  bool _internalLogin = false;
  bool _isSubmitting = false;
  bool _demoModeEnabled = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submitEmailLogin() async {
    if (!(_emailFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final session = _internalLogin
          ? await widget.authSession.signInInternalWithEmail(
              email: _emailController.text,
              password: _passwordController.text,
            )
          : await widget.authService.signInWithEmail(
              email: _emailController.text,
              password: _passwordController.text,
            );
      if (!mounted) return;
      if (_internalLogin) {
        widget.authSession.setSession(session);
      } else {
        widget.authSession.acceptPatientSession(session);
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

  Future<void> _submitPhoneOtp() async {
    if (!(_phoneFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.authService.requestPhoneOtp(
        _phoneController.text,
      );
      if (!mounted) return;
      context.push(
        '/otp-verification',
        extra: {
          'phoneNumber': result.phoneNumber,
          'verificationId': result.verificationId,
          'isPasswordReset': false,
        },
      );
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
      body: SafeArea(
        child: ListView(
          padding: AppSpacing.pagePaddingLarge,
          children: [
            const SizedBox(height: AppSpacing.sm),
            _buildHeader(),
            const SizedBox(height: AppSpacing.lg),
            _buildAudienceToggle(),
            const SizedBox(height: AppSpacing.md),
            _buildModeToggle(),
            const SizedBox(height: AppSpacing.md),
            if (_errorMessage != null) ...[
              _ErrorBanner(message: _errorMessage!),
              const SizedBox(height: AppSpacing.md),
            ],
            if (_mode == _LoginMode.email)
              _buildEmailForm()
            else
              _buildPhoneOtpForm(),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Belum punya akun? ',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => context.push('/register'),
                  child: Text(
                    'Daftar akun baru',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (!_internalLogin && AppConfig.current.isDev) ...[
              const SizedBox(height: AppSpacing.lg),
              _buildDemoRoleSection(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: AppSpacing.softShadow,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  AppAssets.logoKaritasLogin,
                  width: 64,
                  height: 64,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.local_hospital_rounded,
                    size: 56,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusChip,
                        ),
                      ),
                      child: const Text(
                        'RS Karitas Weetabula',
                        style: AppTextStyles.labelBold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Masuk ke KaritasCare',
                      style: AppTextStyles.h2.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Layanan kesehatan rumah terpercaya untuk keluarga Anda',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModeToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTabButton(
              label: 'Email',
              isSelected: _mode == _LoginMode.email,
              onTap: () => setState(() {
                _mode = _LoginMode.email;
                _errorMessage = null;
              }),
            ),
          ),
          Expanded(
            child: _ModeTabButton(
              label: 'No. HP (OTP)',
              isSelected: _mode == _LoginMode.phoneOtp,
              onTap: () => setState(() {
                _mode = _LoginMode.phoneOtp;
                _errorMessage = null;
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudienceToggle() {
    return SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('Pasien')),
        ButtonSegment(value: true, label: Text('Petugas RS')),
      ],
      selected: {_internalLogin},
      onSelectionChanged: (selection) {
        setState(() {
          _internalLogin = selection.single;
          _mode = _LoginMode.email;
          _errorMessage = null;
        });
      },
    );
  }

  Widget _buildEmailForm() {
    return Form(
      key: _emailFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomTextField(
            controller: _emailController,
            label: 'Alamat Email',
            hint: 'contoh@email.com',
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
          CustomTextField(
            controller: _passwordController,
            label: 'Kata Sandi',
            hint: 'Masukkan kata sandi',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            suffixIcon: IconButton(
              tooltip: _obscurePassword
                  ? 'Tampilkan kata sandi'
                  : 'Sembunyikan kata sandi',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppColors.textSecondary,
              ),
            ),
            validator: (value) {
              if ((value ?? '').length < 6) {
                return 'Kata sandi minimal 6 karakter';
              }
              return null;
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _isSubmitting
                  ? null
                  : () => context.push('/forgot-password'),
              child: Text(
                'Lupa kata sandi?',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          PrimaryButton(
            label: 'Masuk',
            isLoading: _isSubmitting,
            onPressed: _submitEmailLogin,
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneOtpForm() {
    return Form(
      key: _phoneFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhoneInputField(
            controller: _phoneController,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Kami akan mengirimkan kode verifikasi OTP 6 digit ke nomor HP/WhatsApp Anda.',
            style: AppTextStyles.caption,
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Kirim Kode OTP',
            icon: Icons.sms_outlined,
            isLoading: _isSubmitting,
            onPressed: _internalLogin ? null : _submitPhoneOtp,
          ),
        ],
      ),
    );
  }

  Widget _buildDemoRoleSection() {
    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xxs,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        shape: const Border(),
        leading: const Icon(
          Icons.developer_mode_rounded,
          color: AppColors.primary,
        ),
        title: const Text(
          'Mode Uji Peran (Demo Lokal)',
          style: AppTextStyles.titleMedium,
        ),
        subtitle: Text(
          'Akses cepat untuk menguji 7 role aplikasi',
          style: AppTextStyles.caption,
        ),
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Aktifkan mode demo lokal'),
            value: _demoModeEnabled,
            onChanged: (value) => setState(() => _demoModeEnabled = value),
          ),
          if (!_demoModeEnabled)
            const Text('Aktifkan mode demo untuk menampilkan role uji.'),
          if (_demoModeEnabled) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final role in UserRole.values)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: SecondaryButton(
                  label: 'Masuk sebagai ${role.displayName}',
                  variant: role == UserRole.patient
                      ? SecondaryButtonVariant.filled
                      : SecondaryButtonVariant.outlined,
                  onPressed: () => widget.authSession.signInAsDemo(role),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  const _ModeTabButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodyMedium.copyWith(
            fontWeight: FontWeight.w700,
            color: isSelected ? AppColors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
