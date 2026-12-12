import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/widgets/brand/findit_brand.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/widgets/profile_sheets.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';

/// Komponen yang dipakai bersama oleh layar Masuk, Daftar, dan lembar
/// akun (lupa sandi, ganti sandi, verifikasi).

const Color _errorColor = Color(0xFFB42318);

/// Label di atas field + teks bantuan opsional di bawahnya.
class AuthLabeledField extends StatelessWidget {
  const AuthLabeledField({
    super.key,
    required this.label,
    required this.child,
    this.helper,
    this.bottomSpacing = 18,
  });

  final String label;
  final String? helper;
  final Widget child;
  final double bottomSpacing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: BrandColors.ink,
              ),
            ),
          ),
          child,
          if (helper != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                helper!,
                style: const TextStyle(fontSize: 12, color: BrandColors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tombol mata untuk menampilkan/menyembunyikan kata sandi.
class PasswordVisibilityToggle extends StatelessWidget {
  const PasswordVisibilityToggle({
    super.key,
    required this.obscured,
    required this.onPressed,
  });

  final bool obscured;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: obscured ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
      onPressed: onPressed,
      color: BrandColors.muted,
      icon: Icon(
        obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 20,
      ),
    );
  }
}

/// Bilah kekuatan kata sandi + daftar syarat yang belum terpenuhi.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final strength = AuthRules.passwordStrength(password);
    if (strength == PasswordStrength.empty) {
      return const Padding(
        padding: EdgeInsets.only(top: 6, left: 4),
        child: Text(
          'Minimal ${AuthRules.minPasswordLength} karakter, berisi huruf '
          'dan angka.',
          style: TextStyle(fontSize: 12, color: BrandColors.muted),
        ),
      );
    }
    final (level, label, color) = switch (strength) {
      PasswordStrength.weak => (1, 'Lemah', _errorColor),
      PasswordStrength.fair => (2, 'Cukup', const Color(0xFFB54708)),
      _ => (3, 'Kuat', BrandColors.green),
    };
    final checks = [
      (
        ok: password.length >= AuthRules.minPasswordLength,
        text: '${AuthRules.minPasswordLength}+ karakter',
      ),
      (ok: RegExp(r'[A-Za-z]').hasMatch(password), text: 'huruf'),
      (ok: RegExp(r'\d').hasMatch(password), text: 'angka'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 1; i <= 3; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 4,
                    decoration: BoxDecoration(
                      color: i <= level ? color : BrandColors.dotInactive,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final check in checks)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      check.ok
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: check.ok ? BrandColors.green : BrandColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      check.text,
                      style: TextStyle(
                        fontSize: 12,
                        color: check.ok ? BrandColors.ink : BrandColors.muted,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Spanduk merah untuk kesalahan dari server (kredensial salah, dll.).
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 12, onRetry == null ? 14 : 8, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECDCA)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, size: 20, color: _errorColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: Color(0xFF912018),
                ),
              ),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: _errorColor,
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
                child: const Text('Coba lagi'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Kotak informasi krem (mis. "Hanya sivitas Unand...").
class AuthNotice extends StatelessWidget {
  const AuthNotice({
    super.key,
    required this.text,
    this.icon = Icons.verified_user_outlined,
  });

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: BrandColors.cream,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFBE3A0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF8A6300)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Color(0xFF5C4300),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Formatter input nomor WhatsApp: angka, +, spasi, dan tanda hubung.
final List<TextInputFormatter> whatsappInputFormatters = [
  FilteringTextInputFormatter.allow(RegExp(r'[\d+\s-]')),
  LengthLimitingTextInputFormatter(AuthRules.maxWhatsappInputLength),
];

/// Lembar Kebijakan Privasi; dipakai di Daftar dan Profil.
Future<void> showPrivacyPolicySheet(BuildContext context) {
  return showProfileInfoSheet(
    context,
    title: 'Privasi & data saya',
    points: const [
      (
        icon: Icons.badge_outlined,
        title: 'Data akun',
        body:
            'Nama, NIM/NIP, dan email kampus dipakai untuk memastikan '
            'pelapor adalah sivitas Universitas Andalas. Email dan NIM/NIP '
            'tidak ditampilkan ke pengguna lain.',
      ),
      (
        icon: Icons.account_circle_outlined,
        title: 'Foto profil',
        body:
            'Opsional. Foto dipotong persegi, metadata lokasinya dihapus, '
            'dan saat ini hanya tampil di akunmu sendiri. Bisa dihapus '
            'kapan saja dari halaman Profil.',
      ),
      (
        icon: Icons.phone_outlined,
        title: 'Nomor WhatsApp',
        body:
            'Opsional dan tidak pernah ditampilkan di laporan. Nomor hanya '
            'dibagikan setelah klaim disetujui oleh kedua pihak.',
      ),
      (
        icon: Icons.lock_outline_rounded,
        title: 'Kata sandi & keamanan',
        body:
            'Kata sandi disimpan terenkripsi di server. Setelah '
            '${AuthRules.maxFailedAttempts} kali gagal masuk, akun dikunci '
            'sementara untuk mencegah penebakan.',
      ),
      (
        icon: Icons.lock_person_outlined,
        title: 'Detail rahasia barang',
        body:
            'Ciri pembeda yang kamu isi hanya dipakai untuk verifikasi '
            'klaim dan tidak tampil di daftar laporan.',
      ),
      (
        icon: Icons.photo_camera_outlined,
        title: 'Foto & lokasi',
        body:
            'Metadata foto (EXIF) dihapus sebelum diunggah. Lokasi hanya '
            'disimpan sebatas titik kampus yang kamu pilih.',
      ),
      (
        icon: Icons.history_rounded,
        title: 'Masa simpan',
        body:
            'Laporan aktif otomatis kedaluwarsa setelah '
            '${ReportRules.expiryDays} hari. Laporan yang kamu hapus '
            'disembunyikan dari pengguna lain.',
      ),
    ],
  );
}
