import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/home_discovery/widgets/home_bottom_nav.dart';
import 'package:find_it/modules/auth_profile/widgets/profile_sections.dart';
import 'package:find_it/modules/auth_profile/widgets/profile_sheets.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Halaman Akun / Profil.
///
/// Susunan: header hijau â†’ kartu identitas + ringkasan angka â†’
/// menu akun (Laporan saya, Draf, Klaim & matching) â†’ pengaturan
/// (notifikasi, privasi, bantuan, keluar) â†’ versi aplikasi.
///
/// Tampilan ada di `lib/widgets/profile/`; layar ini hanya berisi
/// pengambilan data, state kecil, dan navigasi.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.repository, this.matchingService});

  final ItemRepository? repository;
  final MatchingService? matchingService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _appVersion = 'Find!t versi 1.0 Â· Kelompok 4 Mobile Programming';

  late final ItemRepository _repository =
      widget.repository ?? AppData.repository;
  late final MatchingService _matchingService =
      widget.matchingService ?? AppData.matchingService;

  String? get _userId => AppSession.userId;

  // ---------------------------------------------------------------- Data

  List<Item> get _myReports => _repository.ownedBy(_userId);

  /// Laporan yang selesai karena barang kembali ke pemiliknya
  /// (bukan ditutup manual oleh pelapor).
  int get _returnedCount => _myReports
      .where(
        (item) => item.status == ReportStatus.resolved && !item.isClosedByOwner,
      )
      .length;

  int get _claimCount {
    final userId = _userId;
    if (userId == null) return 0;
    return _matchingService.claims
        .where(
          (claim) =>
              claim.claimantId == userId &&
              claim.status != ClaimStatus.cancelled,
        )
        .length;
  }

  int get _expiringSoonCount {
    final now = DateTime.now();
    return _myReports
        .where((item) => ReportRules.needsExpiryReminder(item, now))
        .length;
  }

  /// Jenis draf yang tersimpan: false = Hilang, true = Ditemukan.
  List<bool> get _draftTypes => [
    for (final isFound in const [false, true])
      if (AppData.reportDrafts.read(isFound: isFound) != null) isFound,
  ];

  // ------------------------------------------------------------- Aksi

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _editProfile() async {
    final result = await showProfileEditSheet(
      context,
      initialName: AppSession.displayName,
      initialWhatsapp: AppSession.whatsapp ?? '',
    );
    if (!mounted || result == null) return;
    setState(() {
      AppSession.customDisplayName = result.name;
      AppSession.whatsapp = result.whatsapp.isEmpty ? null : result.whatsapp;
    });
    _showSnack('Profil diperbarui.');
  }

  Future<void> _openMyReports() async {
    await Navigator.pushNamed<void>(context, AppRoutes.myReports);
    _refresh();
  }

  Future<void> _openDrafts() async {
    final drafts = _draftTypes;
    if (drafts.isEmpty) {
      _showSnack('Belum ada draf laporan.');
      return;
    }
    // Dua draf (Hilang & Ditemukan) â†’ pilih dulu yang mana.
    final isFound = drafts.length == 1
        ? drafts.first
        : await showReportTypePicker(context);
    if (!mounted || isFound == null) return;
    await _openReportForm(isFound);
  }

  Future<void> _openMatching() async {
    await Navigator.pushNamed<void>(
      context,
      AppRoutes.matches,
      arguments: _matchingService,
    );
    _refresh();
  }

  Future<void> _createReport() async {
    final isFound = await showReportTypePicker(context);
    if (!mounted || isFound == null) return;
    await _openReportForm(isFound);
  }

  /// Form Modul 1 otomatis memuat draf jenis yang sama bila ada.
  Future<void> _openReportForm(bool isFound) async {
    final item = await Navigator.pushNamed<Item>(
      context,
      AppRoutes.addReport,
      arguments: isFound,
    );
    if (!mounted) return;
    _refresh();
    if (item != null) _showSnack('Laporan berhasil dipublikasikan.');
  }

  void _toggleMatchAlerts(bool enabled) {
    setState(() => AppSession.matchAlertsEnabled = enabled);
  }

  void _openPrivacy() {
    showProfileInfoSheet(
      context,
      title: 'Privasi & data saya',
      points: const [
        (
          icon: Icons.badge_outlined,
          title: 'Data akun',
          body:
              'Nama, NIM/NIP, dan email kampus dipakai untuk memastikan '
              'pelapor adalah sivitas Universitas Andalas.',
        ),
        (
          icon: Icons.phone_outlined,
          title: 'Nomor WhatsApp',
          body:
              'Tidak pernah ditampilkan di laporan. Nomor hanya dibagikan '
              'setelah klaim disetujui oleh kedua pihak.',
        ),
        (
          icon: Icons.lock_outline_rounded,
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

  void _openHelp() {
    showProfileInfoSheet(
      context,
      title: 'Bantuan & panduan',
      points: const [
        (
          icon: Icons.search_rounded,
          title: 'Kehilangan barang?',
          body:
              'Tekan tombol + lalu pilih "Hilang". Isi ciri barang selengkap '
              'mungkin agar sistem bisa mencocokkannya dengan temuan.',
        ),
        (
          icon: Icons.volunteer_activism_outlined,
          title: 'Menemukan barang?',
          body:
              'Pilih "Ditemukan" dan ambil foto langsung di lokasi. Foto '
              'harus baru (maks. 30 menit) dan dekat lokasi temuan.',
        ),
        (
          icon: Icons.link_rounded,
          title: 'Ada kecocokan',
          body:
              'Buka Matching untuk melihat barang yang mirip. Ajukan klaim '
              'dengan menjawab detail rahasia barang.',
        ),
        (
          icon: Icons.event_repeat_rounded,
          title: 'Laporan hampir berakhir',
          body:
              'Perpanjang atau tutup laporan dari menu Laporan saya. '
              'Pengingat dikirim 7 hari sebelum kedaluwarsa.',
        ),
      ],
      footnote:
          'Masih butuh bantuan? Hubungi pengelola Find!t melalui '
          'layanan kemahasiswaan fakultasmu.',
    );
  }

  Future<void> _signOut() async {
    final confirmed = await confirmSignOut(context);
    if (!mounted || !confirmed) return;
    AppData.reportDrafts
      ..clear(isFound: false)
      ..clear(isFound: true);
    AppSession.signOut();
    Navigator.pushNamedAndRemoveUntil<void>(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  void _onTabSelected(HomeTab tab) {
    switch (tab) {
      case HomeTab.home:
        Navigator.maybePop(context);
      case HomeTab.map:
        Navigator.pushNamed<void>(context, AppRoutes.mapDiscovery);
      case HomeTab.matching:
        _openMatching();
      case HomeTab.account:
        break;
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // --------------------------------------------------------------- Build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ReportColors.background,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const ProfileHeader(),
          ProfileHeaderOverlap(child: _buildIdentityCard()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildAccountMenu(),
                const SizedBox(height: 16),
                _buildSettingsMenu(),
                const SizedBox(height: 16),
                const ProfileFooter(text: _appVersion),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: HomeBottomNav(
        current: HomeTab.account,
        onTabSelected: _onTabSelected,
        onCreate: _createReport,
      ),
    );
  }

  Widget _buildIdentityCard() {
    return ProfileIdentityCard(
      initials: AppSession.initials,
      name: AppSession.displayName,
      email: AppSession.email,
      emailVerified: AppSession.emailVerified,
      onEdit: _editProfile,
      stats: [
        (value: _myReports.length, label: 'Laporan'),
        (value: _returnedCount, label: 'Dikembalikan'),
        (value: _claimCount, label: 'Klaim'),
      ],
    );
  }

  Widget _buildAccountMenu() {
    final expiring = _expiringSoonCount;
    final drafts = _draftTypes.length;
    return ProfileMenuGroup(
      children: [
        ProfileMenuTile(
          key: const Key('profile-my-reports'),
          icon: Icons.assignment_outlined,
          title: 'Laporan saya',
          trailing: expiring > 0
              ? ProfileTileBadge('$expiring segera berakhir')
              : null,
          onTap: _openMyReports,
        ),
        ProfileMenuTile(
          key: const Key('profile-drafts'),
          icon: Icons.description_outlined,
          title: 'Draf laporan',
          trailing: drafts > 0 ? ProfileTileCount(drafts) : null,
          onTap: _openDrafts,
        ),
        ProfileMenuTile(
          key: const Key('profile-matching'),
          icon: Icons.link_rounded,
          title: 'Klaim & matching',
          onTap: _openMatching,
        ),
      ],
    );
  }

  Widget _buildSettingsMenu() {
    return ProfileMenuGroup(
      children: [
        ProfileMenuTile(
          icon: Icons.notifications_none_rounded,
          title: 'Notifikasi kecocokan',
          subtitle: 'Kabari saat ada barang yang mirip',
          tone: ProfileTileTone.neutral,
          onTap: () => _toggleMatchAlerts(!AppSession.matchAlertsEnabled),
          trailing: Switch(
            key: const Key('profile-match-alerts'),
            value: AppSession.matchAlertsEnabled,
            onChanged: _toggleMatchAlerts,
            activeTrackColor: ReportColors.green,
          ),
        ),
        ProfileMenuTile(
          icon: Icons.shield_outlined,
          title: 'Privasi & data saya',
          tone: ProfileTileTone.neutral,
          onTap: _openPrivacy,
        ),
        ProfileMenuTile(
          icon: Icons.help_outline_rounded,
          title: 'Bantuan & panduan',
          tone: ProfileTileTone.neutral,
          onTap: _openHelp,
        ),
        ProfileMenuTile(
          key: const Key('profile-logout'),
          icon: Icons.logout_rounded,
          title: 'Keluar',
          tone: ProfileTileTone.danger,
          showChevron: false,
          onTap: _signOut,
        ),
      ],
    );
  }
}
