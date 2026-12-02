import 'package:flutter/material.dart';

import 'package:find_it/modules/home_discovery/widgets/home_header.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Potongan tampilan halaman Profil (desain "Profil" di kanvas).
///
/// Semua widget di sini tanpa state: data dan aksi diberikan oleh
/// `ProfileScreen`.

// ============================================================ Header

/// Pita hijau berjudul "Profil". Kartu identitas di bawahnya menumpang
/// sebagian di atas pita lewat [ProfileHeaderOverlap].
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, this.title = 'Profil'});
  final String title;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: ColoredBox(
        color: ReportColors.green,
        child: Stack(
          children: [
            const Positioned(
              right: -50,
              top: -60,
              child: _HeaderCircle(size: 200),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, topInset + 20, 20, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderCircle extends StatelessWidget {
  const _HeaderCircle({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0xFF0E6A3F),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Kartu yang menumpang pada pita hijau header.
class ProfileHeaderOverlap extends StatelessWidget {
  const ProfileHeaderOverlap({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      HomeHeaderOverlap(overlap: 56, child: child);
}

// ===================================================== Kartu identitas

/// Satu angka ringkasan di kartu identitas.
typedef ProfileStat = ({int value, String label});

class ProfileIdentityCard extends StatelessWidget {
  const ProfileIdentityCard({
    super.key,
    required this.initials,
    required this.name,
    required this.email,
    required this.emailVerified,
    required this.stats,
    required this.onEdit,
  });

  final String initials;
  final String name;
  final String? email;
  final bool emailVerified;
  final List<ProfileStat> stats;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ReportColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A14282C),
            blurRadius: 26,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _Avatar(initials: initials),
              const SizedBox(width: 14),
              Expanded(
                child: _IdentityText(
                  name: name,
                  email: email,
                  emailVerified: emailVerified,
                ),
              ),
              const SizedBox(width: 8),
              _EditButton(onPressed: onEdit),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _StatTile(stat: stats[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials});
  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ReportColors.lime,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: Color(0xFF0A3D24),
        ),
      ),
    );
  }
}

class _IdentityText extends StatelessWidget {
  const _IdentityText({
    required this.name,
    required this.email,
    required this.emailVerified,
  });

  final String name;
  final String? email;
  final bool emailVerified;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: ReportColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          email ?? 'Masuk dengan NIP',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: ReportColors.muted),
        ),
        const SizedBox(height: 7),
        _VerificationChip(verified: emailVerified),
      ],
    );
  }
}

class _VerificationChip extends StatelessWidget {
  const _VerificationChip({required this.verified});
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final (label, icon, fg, bg) = verified
        ? (
            'Email terverifikasi',
            Icons.check_rounded,
            ReportColors.green,
            const Color(0xFFE1F3E5),
          )
        : (
            'Belum terverifikasi',
            Icons.schedule_rounded,
            ReportColors.warn,
            ReportColors.warnTint,
          );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditButton extends StatelessWidget {
  const _EditButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 44,
      child: IconButton(
        key: const Key('profile-edit'),
        tooltip: 'Ubah profil',
        onPressed: onPressed,
        style: IconButton.styleFrom(
          foregroundColor: ReportColors.ink,
          side: const BorderSide(color: Color(0xFFD4E0DA)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.edit_outlined, size: 18),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});
  final ProfileStat stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: ReportColors.background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            '${stat.value}',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: ReportColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            stat.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: ReportColors.muted),
          ),
        ],
      ),
    );
  }
}

// ========================================================= Grup menu

/// Kartu putih berisi beberapa baris menu dengan garis pemisah.
class ProfileMenuGroup extends StatelessWidget {
  const ProfileMenuGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ReportColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ReportRadius.card),
        side: const BorderSide(color: ReportColors.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, thickness: 1, color: Color(0xFFEEF3F0)),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Warna ikon baris menu.
enum ProfileTileTone { brand, neutral, danger }

class ProfileMenuTile extends StatelessWidget {
  const ProfileMenuTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.tone = ProfileTileTone.brand,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Pengganti panah kanan (mis. badge, angka, atau Switch).
  final Widget? trailing;
  final VoidCallback? onTap;
  final ProfileTileTone tone;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final (iconFg, iconBg, textColor) = switch (tone) {
      ProfileTileTone.brand => (
        ReportColors.green,
        const Color(0xFFE1F3E5),
        ReportColors.ink,
      ),
      ProfileTileTone.neutral => (
        ReportColors.body,
        const Color(0xFFEEF1F0),
        ReportColors.ink,
      ),
      ProfileTileTone.danger => (
        ReportColors.lost,
        ReportColors.lostTint,
        ReportColors.lost,
      ),
    };

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 18, color: iconFg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: tone == ProfileTileTone.danger
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: ReportColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (showChevron && onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: ReportColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Lencana kecil di ujung kanan baris menu (mis. "1 segera berakhir").
class ProfileTileBadge extends StatelessWidget {
  const ProfileTileBadge(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: ReportColors.warnTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ReportColors.warn,
        ),
      ),
    );
  }
}

/// Angka abu-abu di ujung kanan baris menu.
class ProfileTileCount extends StatelessWidget {
  const ProfileTileCount(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$count',
      style: const TextStyle(fontSize: 13, color: ReportColors.muted),
    );
  }
}

// ============================================================ Footer

class ProfileFooter extends StatelessWidget {
  const ProfileFooter({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12, color: ReportColors.muted),
    );
  }
}
