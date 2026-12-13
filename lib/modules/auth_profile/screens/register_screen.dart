import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/widgets/app_snackbar.dart';
import 'package:find_it/core/widgets/brand/findit_brand.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_components.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.repository});

  final AuthRepository? repository;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _nameController = TextEditingController();
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final Map<String, String> _serverErrors = {};

  bool _isLoading = false;
  bool _otpSent = false;
  String? _registrationToken;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  bool _isObscurePassword = true;
  bool _isObscureConfirm = true;
  bool _agreedToPrivacy = false;
  bool _submittedStep1 = false;
  bool _submittedStep2 = false;
  String? _errorMessage;
  AccountRole? _role;
  String? _autoName;

  AuthRepository get _repository => widget.repository ?? AppData.auth;
  bool get _isEmailVerifiedStep => _registrationToken != null;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onEmailChanged);
    _passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    _idController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      [
        _emailController,
        _otpController,
        _nameController,
        _idController,
        _passwordController,
      ].any((c) => c.text.trim().isNotEmpty);

  void _onEmailChanged() {
    final email = _emailController.text;
    final role = AuthRules.roleOfEmail(email);
    final student = AuthRules.parseStudentEmail(email);
    setState(() {
      _role = role;
      if (student != null) {
        if (_idController.text.trim().isEmpty) {
          _idController.text = student.nim;
        }
        final first = AuthRules.capitalize(student.firstName);
        final name = _nameController.text.trim();
        if (name.isEmpty || name == _autoName) {
          _nameController.text = first;
          _autoName = first;
        }
      }
    });
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _requestOtp() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submittedStep1 = true;
      _serverErrors.clear();
      _errorMessage = null;
    });
    if (!(_step1FormKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    try {
      await _repository.requestRegistrationOtp(_emailController.text);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _isLoading = false;
      });
      _startCooldown();
      AppSnack.show(
        context,
        'Kode OTP 6 digit telah dikirim ke '
        '${AuthRules.normalizeEmail(_emailController.text)}. Cek kotak masuk '
        'atau folder Spam.',
        type: AppSnackType.success,
        duration: const Duration(seconds: 6),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (e.field != null) {
          _serverErrors[e.field!] = e.message;
        } else {
          _errorMessage = e.message;
        }
      });
      _step1FormKey.currentState?.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal mengirim OTP. Periksa koneksi internet Anda.';
      });
    }
  }

  Future<void> _verifyOtp() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    final code = _otpController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _errorMessage = 'Masukkan 6 digit kode OTP dari email.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final token = await _repository.verifyRegistrationOtp(
        email: _emailController.text,
        otp: code,
      );
      if (!mounted) return;
      setState(() {
        _registrationToken = token;
        _isLoading = false;
        _errorMessage = null;
      });
      AppSnack.show(
        context,
        'Email kampus terverifikasi! Sekarang lengkapi data akunmu.',
        type: AppSnackType.success,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal memverifikasi kode OTP. Coba lagi.';
      });
    }
  }

  void _resetEmailStep() {
    if (_isLoading) return;
    _cooldownTimer?.cancel();
    setState(() {
      _otpSent = false;
      _registrationToken = null;
      _cooldownSeconds = 0;
      _otpController.clear();
      _errorMessage = null;
      _serverErrors.clear();
    });
  }

  Future<void> _handleRegister() async {
    if (_isLoading || !_isEmailVerifiedStep) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submittedStep2 = true;
      _serverErrors.clear();
      _errorMessage = null;
    });

    final formValid = _step2FormKey.currentState?.validate() ?? false;
    if (!formValid || !_agreedToPrivacy) return;

    setState(() => _isLoading = true);
    try {
      final account = await _repository.register(
        RegistrationData(
          fullName: _nameController.text,
          campusId: _idController.text,
          email: _emailController.text,
          password: _passwordController.text,
        ),
        registrationToken: _registrationToken,
      );
      if (!mounted) return;
      Navigator.pop(context, account.email);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (e.field != null) {
          _serverErrors[e.field!] = e.message;
        } else {
          _errorMessage = e.message;
        }
      });
      _step2FormKey.currentState?.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Gagal menyelesaikan pendaftaran. Silakan periksa koneksi Anda.';
      });
    }
  }

  String? _withServer(String field, String? localError) =>
      localError ?? _serverErrors[field];

  String? _validateEmail(String? v) =>
      _withServer('email', AuthRules.validateCampusEmail(v));

  String? _validateName(String? v) => _withServer(
    'name',
    AuthRules.validateFullName(v, field: 'Nama lengkap'),
  );

  String? _validateCampusId(String? v) => _withServer(
    'campusId',
    AuthRules.validateCampusId(v, role: _role, email: _emailController.text),
  );

  String? _validatePassword(String? v) => _withServer(
    'password',
    AuthRules.validateNewPassword(
      v,
      email: _emailController.text,
      campusId: _idController.text,
    ),
  );

  String? _validateConfirm(String? v) =>
      AuthRules.validateConfirmPassword(v, _passwordController.text);

  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan pendaftaran?'),
        content: const Text('Data yang sudah kamu isi akan hilang.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Lanjut mengisi'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  Future<void> _leave() async {
    if (_isLoading) return;
    if (await _confirmLeave() && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _isLoading) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            Positioned(
              top: -80,
              right: -70,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: BrandColors.green.withValues(alpha: 0.08),
                ),
              ),
            ),
            Positioned(
              top: 48,
              right: 28,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFFF5B700),
                    width: 4,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBar(onBack: _leave),
                    const SizedBox(height: 24),
                    const _Heading(),
                    const SizedBox(height: 18),
                    _StepIndicator(step: _isEmailVerifiedStep ? 2 : 1),
                    const SizedBox(height: 22),
                    if (!_isEmailVerifiedStep)
                      _buildStep1EmailOtp()
                    else
                      _buildStep2AccountDetails(),
                    const SizedBox(height: 12),
                    _LoginPrompt(onLogin: _leave),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1EmailOtp() {
    return Form(
      key: _step1FormKey,
      autovalidateMode: _submittedStep1
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthLabeledField(
            label: 'Email kampus Unand',
            helper:
                'Domain resmi: ${AuthRules.allowedDomainsLabel}. '
                'Kode OTP dikirim langsung ke kotak masuk email ini.',
            child: TextFormField(
              key: const Key('register-email'),
              controller: _emailController,
              enabled: !_isLoading && !_otpSent,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.email],
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                LengthLimitingTextInputFormatter(AuthRules.maxEmailLength),
              ],
              onChanged: (_) => _serverErrors.remove('email'),
              validator: _validateEmail,
              onFieldSubmitted: (_) {
                if (!_otpSent) _requestOtp();
              },
              decoration: brandInputDecoration(
                hint: 'nama@student.unand.ac.id / @unand.ac.id',
                icon: Icons.mail_outline_rounded,
              ),
            ),
          ),
          if (_otpSent) ...[
            const SizedBox(height: 4),
            AuthLabeledField(
              label: 'Kode OTP (6 digit)',
              helper:
                  'Periksa kotak masuk atau folder Spam di email kampusmu. '
                  'Berlaku 10 menit.',
              child: TextFormField(
                key: const Key('otp-input'),
                controller: _otpController,
                enabled: !_isLoading,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 10,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '000000',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: BrandColors.outline),
                  ),
                ),
                onFieldSubmitted: (_) => _verifyOtp(),
              ),
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            AuthErrorBanner(message: _errorMessage!),
          ],
          const SizedBox(height: 20),
          if (!_otpSent)
            BrandPrimaryButton(
              key: const Key('register-send-otp'),
              label: 'Kirim kode OTP ke email',
              trailingIcon: Icons.mark_email_unread_outlined,
              busy: _isLoading,
              onPressed: _requestOtp,
            )
          else ...[
            BrandPrimaryButton(
              key: const Key('otp-verify-submit'),
              label: 'Verifikasi OTP & lanjutkan',
              trailingIcon: Icons.arrow_forward_rounded,
              busy: _isLoading,
              onPressed: _verifyOtp,
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: _isLoading ? null : _resetEmailStep,
                  child: const Text('Ganti email'),
                ),
                TextButton(
                  onPressed: (_isLoading || _cooldownSeconds > 0)
                      ? null
                      : _requestOtp,
                  child: Text(
                    _cooldownSeconds > 0
                        ? 'Kirim ulang ($_cooldownSeconds dtk)'
                        : 'Kirim ulang OTP',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep2AccountDetails() {
    final verifiedEmail = AuthRules.normalizeEmail(_emailController.text);
    return AutofillGroup(
      child: Form(
        key: _step2FormKey,
        autovalidateMode: _submittedStep2
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: BrandColors.green.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: BrandColors.green,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Email Unand terverifikasi OTP',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: BrandColors.greenDeep,
                          ),
                        ),
                        Text(
                          verifiedEmail,
                          style: const TextStyle(
                            fontSize: 13,
                            color: BrandColors.body,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AuthLabeledField(
              label: 'Nama lengkap',
              child: TextFormField(
                key: const Key('register-name'),
                controller: _nameController,
                enabled: !_isLoading,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                inputFormatters: [
                  LengthLimitingTextInputFormatter(AuthRules.maxNameLength),
                ],
                validator: _validateName,
                onChanged: (_) => _autoName = null,
                decoration: brandInputDecoration(
                  hint: 'Sesuai KTM / kartu pegawai',
                  icon: Icons.person_outline_rounded,
                ),
              ),
            ),
            AuthLabeledField(
              label: 'Nomor Identitas (NIM / NIP)',
              helper:
                  'Wajib diisi: NIM ${AuthRules.nimLength} digit atau NIP '
                  '${AuthRules.nipLength} digit sebagai rekam jejak '
                  'pertanggungjawaban sivitas Unand.',
              child: TextFormField(
                key: const Key('register-campus-id'),
                controller: _idController,
                enabled: !_isLoading,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(AuthRules.nipLength),
                ],
                onChanged: (_) => _serverErrors.remove('campusId'),
                validator: _validateCampusId,
                decoration: brandInputDecoration(
                  hint: 'NIM (10 digit) atau NIP (18 digit)',
                  icon: Icons.badge_outlined,
                ),
              ),
            ),
            AuthLabeledField(
              label: 'Kata sandi',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('register-password'),
                    controller: _passwordController,
                    enabled: !_isLoading,
                    obscureText: _isObscurePassword,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        AuthRules.maxPasswordLength,
                      ),
                    ],
                    onChanged: (_) => _serverErrors.remove('password'),
                    validator: _validatePassword,
                    decoration: brandInputDecoration(
                      hint: 'Minimal ${AuthRules.minPasswordLength} karakter',
                      icon: Icons.lock_outline_rounded,
                      suffix: PasswordVisibilityToggle(
                        obscured: _isObscurePassword,
                        onPressed: () => setState(
                          () => _isObscurePassword = !_isObscurePassword,
                        ),
                      ),
                    ),
                  ),
                  PasswordStrengthMeter(password: _passwordController.text),
                ],
              ),
            ),
            AuthLabeledField(
              label: 'Ulangi kata sandi',
              child: TextFormField(
                key: const Key('register-confirm'),
                controller: _confirmPasswordController,
                enabled: !_isLoading,
                obscureText: _isObscureConfirm,
                textInputAction: TextInputAction.done,
                validator: _validateConfirm,
                onFieldSubmitted: (_) => _handleRegister(),
                decoration: brandInputDecoration(
                  hint: 'Ketik ulang kata sandi',
                  icon: Icons.lock_outline_rounded,
                  suffix: PasswordVisibilityToggle(
                    obscured: _isObscureConfirm,
                    onPressed: () => setState(
                      () => _isObscureConfirm = !_isObscureConfirm,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            _PrivacyConsent(
              value: _agreedToPrivacy,
              showError: _submittedStep2 && !_agreedToPrivacy,
              onChanged: _isLoading
                  ? null
                  : (v) => setState(() => _agreedToPrivacy = v),
              onOpenPolicy: () => showPrivacyPolicySheet(context),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              AuthErrorBanner(
                message: _errorMessage!,
                onRetry: _isLoading ? null : _handleRegister,
              ),
            ],
            const SizedBox(height: 24),
            BrandPrimaryButton(
              key: const Key('register-submit'),
              label: 'Buat akun Find!t',
              trailingIcon: Icons.check_circle_outline_rounded,
              busy: _isLoading,
              onPressed: _handleRegister,
            ),
          ],
        ),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    Widget chip(int number, String title) {
      final active = step == number;
      final done = step > number;
      final color = (active || done) ? BrandColors.green : BrandColors.outline;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: active
                ? BrandColors.green.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                done ? Icons.check_circle : Icons.looks_one_outlined,
                size: 16,
                color: (active || done) ? BrandColors.green : BrandColors.body,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$number. $title',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: (active || done)
                        ? BrandColors.greenDeep
                        : BrandColors.body,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(1, 'Verifikasi OTP'),
        const SizedBox(width: 10),
        chip(2, 'Data & Sandi'),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox.square(
          dimension: 44,
          child: IconButton(
            tooltip: 'Kembali ke Masuk',
            onPressed: onBack,
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: BrandColors.greenDeep,
              side: const BorderSide(color: BrandColors.outline),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
        ),
        const SizedBox(width: 14),
        const FinditLogo(variant: FinditLogoVariant.wordmark, height: 24),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Buat akun Find!t',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: BrandColors.greenDeep,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Hanya untuk sivitas Universitas Andalas. Verifikasi email kampus '
          'dengan OTP terlebih dahulu sebelum mengisi data akun.',
          style: TextStyle(fontSize: 14, height: 1.5, color: BrandColors.body),
        ),
      ],
    );
  }
}

class _PrivacyConsent extends StatelessWidget {
  const _PrivacyConsent({
    required this.value,
    required this.showError,
    required this.onChanged,
    required this.onOpenPolicy,
  });

  final bool value;
  final bool showError;
  final ValueChanged<bool>? onChanged;
  final VoidCallback onOpenPolicy;

  static const _errorColor = Color(0xFFB42318);

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    const textStyle = TextStyle(
      fontSize: 13,
      height: 1.5,
      color: BrandColors.body,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 24,
              child: Checkbox(
                key: const Key('register-consent'),
                value: value,
                onChanged: onChanged == null
                    ? null
                    : (v) => onChanged(v ?? false),
                activeColor: BrandColors.green,
                side: BorderSide(
                  color: showError ? _errorColor : BrandColors.outline,
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onChanged == null ? null : () => onChanged(!value),
                child: const Text.rich(
                  TextSpan(
                    text: 'Saya setuju data saya diproses sesuai ',
                    children: [
                      TextSpan(
                        text: 'Kebijakan Privasi Find!t',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: BrandColors.green,
                        ),
                      ),
                      TextSpan(text: ' untuk keperluan pelaporan barang.'),
                    ],
                  ),
                  style: textStyle,
                ),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 28),
          child: TextButton.icon(
            key: const Key('register-privacy-policy'),
            onPressed: onOpenPolicy,
            style: TextButton.styleFrom(
              foregroundColor: BrandColors.green,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.shield_outlined, size: 16),
            label: const Text('Baca kebijakan privasi'),
          ),
        ),
        if (showError)
          const Padding(
            padding: EdgeInsets.only(left: 36),
            child: Text(
              'Centang persetujuan ini untuk melanjutkan.',
              style: TextStyle(fontSize: 12, color: _errorColor),
            ),
          ),
      ],
    );
  }
}

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt({required this.onLogin});
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Sudah punya akun?',
          style: TextStyle(fontSize: 14, color: BrandColors.body),
        ),
        TextButton(
          onPressed: onLogin,
          style: TextButton.styleFrom(
            foregroundColor: BrandColors.green,
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: const Text('Masuk'),
        ),
      ],
    );
  }
}
