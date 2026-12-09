import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_buttons.dart';
import '../data/patient_auth_service.dart';

/// 6-digit OTP verification screen with resend countdown timer per DESIGN.md.
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.authSession,
    required this.phoneNumber,
    this.verificationId,
    this.isPasswordReset = false,
    this.authService = const PatientAuthService(),
  });

  final AuthSessionNotifier authSession;
  final String phoneNumber;
  final String? verificationId;
  final bool isPasswordReset;
  final PatientAuthService authService;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  static const int _otpLength = 6;
  static const int _initialCountdown = 60;

  late final List<TextEditingController> _digitControllers;
  late final List<FocusNode> _focusNodes;
  Timer? _timer;
  int _secondsRemaining = _initialCountdown;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _activeVerificationId;

  @override
  void initState() {
    super.initState();
    _activeVerificationId = widget.verificationId;
    _digitControllers = List.generate(
      _otpLength,
      (_) => TextEditingController(),
    );
    _focusNodes = List.generate(_otpLength, (_) => FocusNode());
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _digitControllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsRemaining = _initialCountdown);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  String get _otpCode => _digitControllers.map((c) => c.text.trim()).join();

  Future<void> _resendOtp() async {
    setState(() => _errorMessage = null);
    try {
      final result = await widget.authService.requestPhoneOtp(
        widget.phoneNumber,
      );
      if (!mounted) return;
      _activeVerificationId = result.verificationId;
      _startTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kode OTP baru dikirim ke ${widget.phoneNumber}'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otpCode;
    if (code.length < _otpLength) {
      setState(() {
        _errorMessage = 'Masukkan 6 digit kode OTP secara lengkap.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final session = await widget.authService.verifyPhoneOtp(
        phoneNumber: widget.phoneNumber,
        smsCode: code,
        verificationId: _activeVerificationId,
      );
      if (!mounted) return;
      if (widget.isPasswordReset) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Verifikasi OTP berhasil. Anda kini masuk ke akun Anda.',
            ),
          ),
        );
      }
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
      appBar: AppBar(title: const Text('Verifikasi OTP')),
      body: SafeArea(
        child: ListView(
          padding: AppSpacing.pagePaddingLarge,
          children: [
            const CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.accent,
              child: Icon(
                Icons.verified_user_outlined,
                size: 32,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Masukkan Kode OTP',
              textAlign: TextAlign.center,
              style: AppTextStyles.h2.copyWith(color: AppColors.primary),
            ),
            const SizedBox(height: 6),
            Text(
              'Kode 6 digit telah dikirim ke ${widget.phoneNumber}',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(_otpLength, (index) {
                return SizedBox(
                  width: 48,
                  height: 56,
                  child: TextField(
                    key: Key('otp-digit-$index'),
                    controller: _digitControllers[index],
                    focusNode: _focusNodes[index],
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 1,
                    style: AppTextStyles.h2.copyWith(color: AppColors.primary),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      counterText: '',
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (value) {
                      if (value.isNotEmpty && index < _otpLength - 1) {
                        _focusNodes[index + 1].requestFocus();
                      } else if (value.isEmpty && index > 0) {
                        _focusNodes[index - 1].requestFocus();
                      }
                    },
                  ),
                );
              }),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.error,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: widget.isPasswordReset
                  ? 'Verifikasi & Pulihkan Akun'
                  : 'Verifikasi & Masuk',
              isLoading: _isSubmitting,
              onPressed: _verifyOtp,
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: _secondsRemaining > 0
                  ? Text(
                      'Kirim ulang OTP dalam $_secondsRemaining detik',
                      style: AppTextStyles.caption,
                    )
                  : TextButton(
                      onPressed: _isSubmitting ? null : _resendOtp,
                      child: Text(
                        'Kirim Ulang Kode OTP',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: _isSubmitting ? null : () => context.pop(),
              child: Text(
                'Ubah Nomor HP',
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
