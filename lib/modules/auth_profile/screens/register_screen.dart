import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/widgets/brand/findit_brand.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_components.dart';

/// Halaman pendaftaran akun Find!t.
///
/// Urutan field: email kampus dulu, karena domainnya menentukan peran
/// (mahasiswa → NIM 10 digit, dosen/tendik → NIP 18 digit). Saat berhasil,
/// halaman ditutup dengan mengembalikan email agar Masuk bisa mengisinya.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.repository});

  /// Untuk pengujian; default [AppData.auth].
  final AuthRepository? repository;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  final _idController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  /// Kesalahan dari server per field (mis. email sudah terdaftar).
  final Map<String, String> _serverErrors = {};

  bool _isLoading = false;
  bool _isObscurePassword = true;
  bool _isObscureConfirm = true;
  bool _agreedToPrivacy = false;
  bool _submittedOnce = false;
  String? _errorMessage;
  AccountRole? _role;

  AuthRepository get _repository => widget.repository ?? AppData.auth;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onEmailChanged);
    _passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nameController.dispose();
    _idController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      [
        _emailController,
        _nameController,
        _idController,
        _phoneController,
        _passwordController,
      ].any((c) => c.text.trim().isNotEmpty);

  /// Nama depan yang terakhir diisi otomatis dari email (agar tidak
  /// menimpa nama yang diketik sendiri oleh pengguna).
  String? _autoName;

  void _onEmailChanged() {
    final email = _emailController.text;
    final role = AuthRules.roleOfEmail(email);
    final student = AuthRules.parseStudentEmail(email);
    setState(() {
      final roleChanged = role != _role;
      _role = role;
      if (role == AccountRole.student) {
        // Mahasiswa: NIM diambil dari email (NIM_namadepan@...).
        final nim = student?.nim ?? '';
        if (_idController.text != nim) _idController.text = nim;
        // Isi nama depan bila kolom nama masih kosong / masih hasil otomatis.
        final first = student == null
            ? null
            : AuthRules.capitalize(student.firstName);
        final name = _nameController.text.trim();
        if (first != null && (name.isEmpty || name == _autoName)) {
          _nameController.text = first;
          _autoName = first;
        }
      } else if (roleChanged) {
        // Keluar dari mode mahasiswa: kosongkan NIM hasil otomatis.
        _idController.clear();
      }
    });
  }

  bool get _idFromEmail => _role == AccountRole.student;

  // ------------------------------------------------------------ Aksi

  Future<void> _handleRegister() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submittedOnce = true;
      _serverErrors.clear();
      _errorMessage = null;
    });

    final formValid = _formKey.currentState!.validate();
    if (!formValid || !_agreedToPrivacy) return;

    setState(() => _isLoading = true);
    try {
      final account = await _repository.register(
        RegistrationData(
          fullName: _nameController.text,
          campusId: _idController.text,
          email: _emailController.text,
          password: _passwordController.text,
          whatsapp: _phoneController.text,
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, account.email);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.field != null) {
          _serverErrors[e.field!] = e.message;
        } else {
          _errorMessage = e.message;
        }
      });
      _formKey.currentState!.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Gagal melakukan registrasi. Silakan periksa koneksi Anda.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Konfirmasi sebelum meninggalkan form yang sudah diisi.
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

  // ------------------------------------------------------------ Validasi

  String? _withServer(String field, String? localError) =>
      localError ?? _serverErrors[field];

  String? _validateEmail(String? v) =>
      _withServer('email', AuthRules.validateCampusEmail(v));

  String? _validateName(String? v) => _withServer(
    'name',
    AuthRules.validateFullName(v, field: 'Nama lengkap'),
  );

  String? _validateCampusId(String? v) {
    // Mahasiswa: NIM mengikuti email; kesalahan sudah tampil di field email.
    if (_idFromEmail &&
        AuthRules.parseStudentEmail(_emailController.text) == null) {
      return null;
    }
    return _withServer(
      'campusId',
      AuthRules.validateCampusId(
        v,
        role: _role,
        email: _emailController.text,
      ),
    );
  }

  String? _validatePassword(String? v) => _withServer(
    'password',
    AuthRules.validateNewPassword(
      v,
      email: _emailController.text,
      campusId: _idController.text,
    ),
  );

  String? _validateConfirm(String? value) =>
      AuthRules.validateConfirmPassword(value, _passwordController.text);

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Kembali selalu lewat _leave: konfirmasi bila form sudah diisi,
      // dan dikunci selama proses daftar berjalan.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isLoading) _leave();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(
          children: [
            const Positioned(
              right: -80,
              top: -110,
              child: BrandBlob(size: 240, color: BrandColors.mint),
            ),
            const Positioned(
              right: 30,
              top: 84,
              child: BrandRing(size: 34, stroke: 7),
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _submittedOnce
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TopBar(onBack: _leave),
                        const SizedBox(height: 28),
                        const _Heading(),
                        const SizedBox(height: 28),
                        ..._buildFields(),
                        const SizedBox(height: 4),
                        _PrivacyConsent(
                          value: _agreedToPrivacy,
                          showError: _submittedOnce && !_agreedToPrivacy,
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
                          label: 'Daftar & kirim verifikasi',
                          trailingIcon: Icons.arrow_forward_rounded,
                          busy: _isLoading,
                          onPressed: _handleRegister,
                        ),
                        const SizedBox(height: 12),
                        _LoginPrompt(onLogin: _leave),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFields() {
    final role = _role;
    final idLabel = switch (role) {
      AccountRole.staff => 'NIP (opsional)',
      AccountRole.student => 'NIM',
      null => 'NIM / NIP',
    };
    final idMax = role == null
        ? AuthRules.nipLength
        : AuthRules.idLengthFor(role);
    return [
      AuthLabeledField(
        label: 'Email kampus',
        helper: switch (role) {
          null =>
            'Mahasiswa: NIM_namadepan@${AuthRules.studentDomain}. '
                'Tautan verifikasi dikirim ke email ini.',
          AccountRole.student =>
            'Mahasiswa. Nama depan di email tampil di Beranda.',
          AccountRole.staff =>
            'Dosen / Tendik. Tautan verifikasi dikirim ke email ini.',
        },
        child: TextFormField(
          key: const Key('register-email'),
          controller: _emailController,
          enabled: !_isLoading,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.email],
          inputFormatters: [
            FilteringTextInputFormatter.deny(RegExp(r'\s')),
            LengthLimitingTextInputFormatter(AuthRules.maxEmailLength),
          ],
          onChanged: (_) => _serverErrors.remove('email'),
          validator: _validateEmail,
          decoration: brandInputDecoration(
            hint: AuthRules.studentEmailExample,
            icon: Icons.mail_outline_rounded,
          ),
        ),
      ),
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
        label: idLabel,
        helper: switch (role) {
          null =>
            'NIM ${AuthRules.nimLength} digit (mahasiswa) atau NIP '
                '${AuthRules.nipLength} digit (dosen/tendik).',
          AccountRole.student =>
            'Diisi otomatis dari email kampus, tidak dapat diubah.',
          AccountRole.staff =>
            'Isi bila punya NIP ${AuthRules.nipLength} digit, agar bisa '
                'masuk dengan NIP. Tidak ditampilkan ke pengguna lain.',
        },
        child: TextFormField(
          key: const Key('register-campus-id'),
          controller: _idController,
          enabled: !_isLoading,
          readOnly: _idFromEmail,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(idMax),
          ],
          onChanged: (_) => _serverErrors.remove('campusId'),
          validator: _validateCampusId,
          decoration: brandInputDecoration(
            hint: switch (role) {
              AccountRole.staff => 'mis. 198703152015041002',
              AccountRole.student => 'Mengikuti email',
              null => 'mis. 2411522019',
            },
            icon: _idFromEmail ? Icons.lock_outline_rounded : Icons.badge_outlined,
          ),
        ),
      ),
      AuthLabeledField(
        label: 'Nomor WhatsApp (opsional)',
        helper: 'Hanya dibagikan setelah klaim disetujui kedua pihak.',
        child: TextFormField(
          key: const Key('register-whatsapp'),
          controller: _phoneController,
          enabled: !_isLoading,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: whatsappInputFormatters,
          validator: AuthRules.validateWhatsapp,
          decoration: brandInputDecoration(
            hint: '08xxxxxxxxxx',
            icon: Icons.phone_outlined,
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
                LengthLimitingTextInputFormatter(AuthRules.maxPasswordLength),
              ],
              onChanged: (_) => _serverErrors.remove('password'),
              validator: _validatePassword,
              decoration: brandInputDecoration(
                hint: 'Minimal ${AuthRules.minPasswordLength} karakter',
                icon: Icons.lock_outline_rounded,
                suffix: PasswordVisibilityToggle(
                  obscured: _isObscurePassword,
                  onPressed: () =>
                      setState(() => _isObscurePassword = !_isObscurePassword),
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
              onPressed: () =>
                  setState(() => _isObscureConfirm = !_isObscureConfirm),
            ),
          ),
        ),
      ),
    ];
  }
}

// ======================================================= Widget privat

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
          'Hanya untuk sivitas Universitas Andalas. Datamu dipakai untuk '
          'memastikan setiap laporan bisa dipercaya.',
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
