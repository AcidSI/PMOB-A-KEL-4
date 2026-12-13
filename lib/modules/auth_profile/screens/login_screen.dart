import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:find_it/core/widgets/app_snackbar.dart';
import 'package:find_it/core/widgets/server_config_sheet.dart';
import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/main.dart' show notificationService;
import 'package:find_it/core/widgets/brand/findit_brand.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_components.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_sheets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.repository});

  final AuthRepository? repository;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identityController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _hasAttemptedSubmit = false;
  bool _busy = false;
  String? _error;

  AuthRepository get _repository => widget.repository ?? AppData.auth;

  @override
  void dispose() {
    _identityController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _hasAttemptedSubmit = true;
      _error = null;
    });
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      final account = await _repository.signIn(
        identity: _identityController.text,
        password: _passwordController.text,
        fcmInstallationId: notificationService.installationId.value,
      );
      if (!mounted) return;
      AppSession.start(
        account,
        accessToken: _repository.lastAccessToken,
        refreshToken: _repository.lastRefreshToken,
        sessionId: _repository.lastSessionId,
      );
      if (ApiClient.instance.isConfigured) {
        final fid = notificationService.installationId.value;
        if (fid != null && fid.isNotEmpty) {
          ApiClient.instance.syncFcmToken(fid);
        }
        AppData.matchingService.syncFromServer();
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pushReplacementNamed(context, AppRoutes.home);
      if (!account.emailVerified) {
        messenger.showSnackBar(
          AppSnack.build(
            context,
            'Email kampus belum terverifikasi. Verifikasi dari halaman '
            'Profil agar bisa mengajukan klaim.',
            type: AppSnackType.warning,
          ),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _busy = false;
      });
      if (e.code == AuthErrorCode.invalidCredentials && !kIsWeb) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _passwordFocus.requestFocus();
          _passwordController.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _passwordController.text.length,
          );
        });
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _openRegister() async {
    if (_busy) return;
    final email = await Navigator.pushNamed<String>(
      context,
      AppRoutes.register,
    );
    if (!mounted || email == null || email.isEmpty) return;
    setState(() {
      _identityController.text = email;
      _passwordController.clear();
      _error = null;
    });
    if (!kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _passwordFocus.requestFocus();
      });
    }
    AppSnack.show(
      context,
      'Akun $email terverifikasi OTP. Masukkan kata sandimu untuk masuk.',
      type: AppSnackType.success,
      duration: const Duration(seconds: 6),
    );
  }

  void _forgotPassword() {
    final identity = AuthRules.normalizeIdentity(_identityController.text);
    showForgotPasswordSheet(
      context,
      repository: _repository,
      initialEmail: identity.contains('@') ? identity : '',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          const Positioned(
            left: -70,
            top: -120,
            child: BrandBlob(size: 260, color: BrandColors.mint),
          ),
          const Positioned(right: 34, top: 46, child: BrandRing()),
          const Positioned(left: 40, top: 156, child: BrandLeaf(width: 30)),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: GestureDetector(
                      onLongPress: () => showServerConfigSheet(context),
                      child: const FinditLogo(width: 150),
                    ),
                  ),
                  const SizedBox(height: 26),
                  const _Heading(),
                  const SizedBox(height: 22),
                  _buildForm(),
                  const SizedBox(height: 16),
                  const AuthNotice(
                    text:
                        'Hanya sivitas Unand yang dapat masuk, supaya '
                        'setiap laporan bisa dipercaya.',
                  ),
                  const SizedBox(height: 18),
                  _RegisterPrompt(onRegister: _openRegister),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return IgnorePointer(
      ignoring: _busy,
      child: AutofillGroup(
      child: Form(
        key: _formKey,
        autovalidateMode: _hasAttemptedSubmit
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthLabeledField(
              label: 'Email kampus, NIM, atau NIP',
              bottomSpacing: 16,
              child: TextFormField(
                key: const Key('login-identity'),
                controller: _identityController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                autofillHints: const [
                  AutofillHints.email,
                  AutofillHints.username,
                ],
                validator: AuthRules.validateLoginIdentity,
                onChanged: (_) => _clearError(),
                onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                decoration: brandInputDecoration(
                  hint: AuthRules.studentEmailExample,
                  icon: Icons.mail_outline,
                ),
              ),
            ),
            AuthLabeledField(
              label: 'Kata sandi',
              bottomSpacing: 0,
              child: TextFormField(
                key: const Key('login-password'),
                controller: _passwordController,
                focusNode: _passwordFocus,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                validator: AuthRules.validateLoginPassword,
                onChanged: (_) => _clearError(),
                onFieldSubmitted: (_) => _submit(),
                decoration: brandInputDecoration(
                  hint: 'Kata sandi akunmu',
                  icon: Icons.lock_outline,
                  suffix: PasswordVisibilityToggle(
                    obscured: _obscurePassword,
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('login-forgot'),
                onPressed: _busy ? null : _forgotPassword,
                style: TextButton.styleFrom(
                  foregroundColor: BrandColors.green,
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
                child: const Text('Lupa kata sandi?'),
              ),
            ),
            if (_error != null) ...[
              AuthErrorBanner(message: _error!),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 4),
            BrandPrimaryButton(
              key: const Key('login-submit'),
              label: 'Masuk',
              trailingIcon: Icons.arrow_forward,
              busy: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
      ),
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
          'Masuk ke akunmu',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: BrandColors.greenDeep,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Gunakan email kampus, NIM, atau NIP Universitas Andalas.',
          style: TextStyle(fontSize: 14, color: BrandColors.body),
        ),
      ],
    );
  }
}

class _RegisterPrompt extends StatelessWidget {
  const _RegisterPrompt({required this.onRegister});
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Belum punya akun?',
          style: TextStyle(fontSize: 14, color: BrandColors.body),
        ),
        TextButton(
          key: const Key('login-register'),
          onPressed: onRegister,
          style: TextButton.styleFrom(
            foregroundColor: BrandColors.green,
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: const Text('Daftar sekarang'),
        ),
      ],
    );
  }
}
