import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:find_it/core/widgets/brand/findit_brand.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_components.dart';

Future<T?> _showAuthSheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: child,
      ),
    ),
  );
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: BrandColors.greenDeep,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 13,
            height: 1.5,
            color: BrandColors.body,
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

Future<void> showForgotPasswordSheet(
  BuildContext context, {
  required AuthRepository repository,
  String initialEmail = '',
}) {
  return _showAuthSheet<void>(
    context,
    _ForgotPasswordSheet(repository: repository, initialEmail: initialEmail),
  );
}

class _ForgotPasswordSheet extends StatefulWidget {
  const _ForgotPasswordSheet({
    required this.repository,
    required this.initialEmail,
  });

  final AuthRepository repository;
  final String initialEmail;

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  bool _done = false;
  bool _obscureNew = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.requestPasswordReset(_emailController.text);
      if (mounted) setState(() => _sent = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReset() async {
    if (!_resetFormKey.currentState!.validate()) return;
    final otp = _otpController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _error = 'Masukkan 6 digit kode OTP dari email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.confirmPasswordReset(
        email: _emailController.text,
        otp: otp,
        newPassword: _newPasswordController.text,
      );
      if (mounted) setState(() => _done = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 48,
            color: BrandColors.green,
          ),
          const SizedBox(height: 12),
          const _SheetTitle(
            'Kata sandi diperbarui',
            'Kata sandi barumu sudah aktif. Silakan masuk kembali dengan '
                'kata sandi yang baru.',
          ),
          BrandPrimaryButton(
            label: 'Kembali ke Masuk',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    }
    if (_sent) {
      return Form(
        key: _resetFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetTitle(
              'Masukkan kode OTP',
              'Jika ${AuthRules.normalizeEmail(_emailController.text)} '
                  'terdaftar, kode OTP 6 digit telah dikirim (berlaku 15 menit). '
                  'Periksa kotak masuk atau folder Spam.',
            ),
            AuthLabeledField(
              label: 'Kode OTP (6 digit)',
              child: TextFormField(
                controller: _otpController,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: brandInputDecoration(
                  hint: '6 digit dari email',
                  icon: Icons.pin_outlined,
                ),
              ),
            ),
            AuthLabeledField(
              label: 'Kata sandi baru',
              child: TextFormField(
                controller: _newPasswordController,
                enabled: !_busy,
                obscureText: _obscureNew,
                validator: (v) => AuthRules.validateNewPassword(
                  v,
                  email: _emailController.text,
                ),
                decoration: brandInputDecoration(
                  hint: 'Minimal 8 karakter (huruf & angka)',
                  icon: Icons.lock_outline_rounded,
                  suffix: PasswordVisibilityToggle(
                    obscured: _obscureNew,
                    onPressed: () => setState(() => _obscureNew = !_obscureNew),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              AuthErrorBanner(message: _error!),
              const SizedBox(height: 12),
            ],
            BrandPrimaryButton(
              label: 'Simpan kata sandi baru',
              busy: _busy,
              onPressed: _confirmReset,
            ),
          ],
        ),
      );
    }
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetTitle(
            'Lupa kata sandi?',
            'Masukkan email kampus yang terdaftar. Kami kirim kode OTP 6 digit '
                'untuk membuat kata sandi baru.',
          ),
          AuthLabeledField(
            label: 'Email kampus',
            child: TextFormField(
              key: const Key('forgot-email'),
              controller: _emailController,
              enabled: !_busy,
              autofocus: widget.initialEmail.isEmpty,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.send,
              validator: AuthRules.validateCampusEmail,
              onFieldSubmitted: (_) => _submit(),
              decoration: brandInputDecoration(
                hint: AuthRules.studentEmailExample,
                icon: Icons.mail_outline_rounded,
              ),
            ),
          ),
          if (_error != null) ...[
            AuthErrorBanner(message: _error!),
            const SizedBox(height: 16),
          ],
          BrandPrimaryButton(
            key: const Key('forgot-submit'),
            label: 'Kirim kode OTP',
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

Future<UserAccount?> showVerifyEmailSheet(
  BuildContext context, {
  required AuthRepository repository,
  required UserAccount account,
}) {
  return _showAuthSheet<UserAccount>(
    context,
    _VerifyEmailSheet(repository: repository, account: account),
  );
}

class _VerifyEmailSheet extends StatefulWidget {
  const _VerifyEmailSheet({required this.repository, required this.account});
  final AuthRepository repository;
  final UserAccount account;

  @override
  State<_VerifyEmailSheet> createState() => _VerifyEmailSheetState();
}

class _VerifyEmailSheetState extends State<_VerifyEmailSheet> {
  Timer? _ticker;
  Duration _cooldown = Duration.zero;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _refreshCooldown();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _refreshCooldown() {
    _cooldown = widget.repository.verificationCooldown(widget.account.id);
    _ticker?.cancel();
    if (_cooldown > Duration.zero) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _cooldown = widget.repository.verificationCooldown(
            widget.account.id,
          );
        });
        if (_cooldown == Duration.zero) _ticker?.cancel();
      });
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.repository.sendVerificationEmail(widget.account.id);
      _message = 'Tautan verifikasi dikirim ulang.';
    } on AuthException catch (e) {
      _message = e.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _refreshCooldown();
    });
  }

  Future<void> _simulateVerified() async {
    setState(() => _busy = true);
    final account = await widget.repository.confirmEmailVerification(
      widget.account.id,
    );
    if (mounted) Navigator.pop(context, account);
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _cooldown > Duration.zero;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(
          Icons.mark_email_unread_outlined,
          size: 48,
          color: BrandColors.green,
        ),
        const SizedBox(height: 12),
        _SheetTitle(
          'Verifikasi email kampus',
          'Buka tautan yang kami kirim ke ${widget.account.email}. Sebelum '
              'terverifikasi, kamu belum bisa mengajukan klaim dan laporanmu '
              'tidak diberi tanda "terverifikasi".',
        ),
        if (_message != null) ...[
          AuthNotice(text: _message!, icon: Icons.info_outline_rounded),
          const SizedBox(height: 16),
        ],
        BrandPrimaryButton(
          key: const Key('verify-resend'),
          label: waiting
              ? 'Kirim ulang (${_cooldown.inSeconds} dtk)'
              : 'Kirim ulang tautan',
          busy: _busy,
          onPressed: waiting ? null : _resend,
        ),
        if (kDebugMode) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const Key('verify-simulate'),
            onPressed: _busy ? null : _simulateVerified,
            child: const Text('Tandai terverifikasi (simulasi, mode debug)'),
          ),
        ],
      ],
    );
  }
}

Future<bool> showChangePasswordSheet(
  BuildContext context, {
  required AuthRepository repository,
  required UserAccount account,
}) async {
  final result = await _showAuthSheet<bool>(
    context,
    _ChangePasswordSheet(repository: repository, account: account),
  );
  return result ?? false;
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({required this.repository, required this.account});
  final AuthRepository repository;
  final UserAccount account;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  final Map<String, String> _serverErrors = {};
  bool _obscure = true;
  bool _busy = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _newController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _serverErrors.clear();
    });
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.changePassword(
        widget.account.id,
        currentPassword: _currentController.text,
        newPassword: _newController.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _serverErrors[e.field ?? 'password'] = e.message);
      _formKey.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _toggle() => PasswordVisibilityToggle(
    obscured: _obscure,
    onPressed: () => setState(() => _obscure = !_obscure),
  );

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SheetTitle(
            'Ganti kata sandi',
            'Gunakan kata sandi yang tidak dipakai di layanan lain.',
          ),
          AuthLabeledField(
            label: 'Kata sandi saat ini',
            child: TextFormField(
              key: const Key('change-current'),
              controller: _currentController,
              enabled: !_busy,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.next,
              onChanged: (_) => _serverErrors.remove('currentPassword'),
              validator: (v) =>
                  _serverErrors['currentPassword'] ??
                  AuthRules.validateLoginPassword(v),
              decoration: brandInputDecoration(
                icon: Icons.lock_outline_rounded,
                suffix: _toggle(),
              ),
            ),
          ),
          AuthLabeledField(
            label: 'Kata sandi baru',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('change-new'),
                  controller: _newController,
                  enabled: !_busy,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _serverErrors.remove('password'),
                  validator: (v) =>
                      _serverErrors['password'] ??
                      AuthRules.validateNewPassword(
                        v,
                        email: widget.account.email,
                        campusId: widget.account.campusId,
                      ),
                  decoration: brandInputDecoration(
                    icon: Icons.lock_reset_rounded,
                  ),
                ),
                PasswordStrengthMeter(password: _newController.text),
              ],
            ),
          ),
          AuthLabeledField(
            label: 'Ulangi kata sandi baru',
            child: TextFormField(
              key: const Key('change-confirm'),
              controller: _confirmController,
              enabled: !_busy,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) =>
                  AuthRules.validateConfirmPassword(v, _newController.text),
              decoration: brandInputDecoration(
                icon: Icons.lock_reset_rounded,
              ),
            ),
          ),
          BrandPrimaryButton(
            key: const Key('change-submit'),
            label: 'Simpan kata sandi',
            busy: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
