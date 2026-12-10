import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/modules/matching_claim/screens/claim_screens.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/modules/reporting/screens/add_report_screen.dart';
import 'package:find_it/modules/reporting/widgets/report_actions.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';
import 'package:find_it/widgets/detail/detail_hero.dart';
import 'package:find_it/widgets/detail/detail_sections.dart';
import 'package:find_it/widgets/detail/photo_viewer_screen.dart';

/// Detail laporan (FR-R03) beserta aksi pemilik: ubah (FR-R04), hapus
/// (FR-R05), perpanjang & tutup laporan (FR-R10).
///
/// Susunan: foto → kartu putih (label, judul, deskripsi, info barang,
/// pelapor, info rahasia/masa berlaku, aksi pemilik) → aksi utama.
///
/// Aksi utama untuk pengguna lain (bukan pemilik). Chat sengaja tidak ada
/// di sini: sebelum klaim disetujui, komunikasi lewat komentar klaim, dan
/// WhatsApp baru dibuka setelah klaim disetujui (mencegah pengklaim
/// memancing detail pembeda lewat chat).
/// - Laporan Ditemukan → Ajukan klaim / Lihat status klaim /
///   Laporkan kehilangan (bila belum punya laporan Hilang yang cocok).
/// - Laporan Hilang → Saya menemukan barang ini (buka form Ditemukan).
///
/// Mengembalikan id laporan lewat `pop` bila laporan dihapus. Pemanggil
/// sebaiknya tetap memuat ulang daftar karena laporan bisa berubah.
class DetailScreen extends StatefulWidget {
  final Item item;
  final ItemRepository? repository;
  final MatchingService? matchingService;
  const DetailScreen({
    super.key,
    required this.item,
    this.repository,
    this.matchingService,
  });

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  static const _heroHeight = 300.0;

  /// Seberapa jauh kartu putih menumpuk bagian bawah foto.
  static const _sheetOverlap = 28.0;

  late final ItemRepository _repository;
  late final ReportActions _actions;
  late final MatchingService _matching;
  late Item _item;
  int _photoIndex = 0;

  bool get _isOwner => _item.isOwnedBy(AppSession.userId);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppData.repository;
    _actions = ReportActions(repository: _repository);
    _matching =
        widget.matchingService ??
        (identical(_repository, AppData.repository)
            ? AppData.matchingService
            : MatchingService(items: _repository.items));
    // Ambil versi terbaru dari repository (bisa saja sudah diubah).
    _item = _repository.findById(widget.item.id) ?? widget.item;
  }

  // ------------------------------------------------------------- Aksi

  void _apply(ReportActionResult? result) {
    if (!mounted || result == null) return;
    switch (result) {
      case ReportUpdated(:final item):
        setState(() {
          _item = item;
          _photoIndex = 0;
        });
      case ReportDeleted():
        Navigator.pop<String>(context, _item.id);
    }
  }

  Future<void> _edit() async {
    final updated = await Navigator.pushNamed<Item>(
      context,
      AppRoutes.editReport,
      arguments: _item,
    );
    if (!mounted || updated == null) return;
    // Form sudah menyimpan ke repository dan memicu matching.
    setState(() {
      _item = updated;
      _photoIndex = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Laporan berhasil diperbarui.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openMap() => Navigator.pushNamed<void>(
    context,
    AppRoutes.mapDiscovery,
    arguments: _item,
  );

  // ------------------------------------------------ Klaim & kecocokan

  String? get _userId => AppSession.userId;

  /// Klaim aktif pengguna untuk barang temuan ini (bila ada).
  Claim? get _myClaim {
    final userId = _userId;
    if (userId == null) return null;
    for (final claim in _matching.claims) {
      if (claim.foundItemId == _item.id &&
          claim.claimantId == userId &&
          claim.status != ClaimStatus.cancelled) {
        return claim;
      }
    }
    return null;
  }

  /// Kecocokan terbaik antara laporan Hilang milik pengguna dan barang
  /// temuan ini. Klaim (Modul 3) hanya bisa diajukan lewat kecocokan.
  ItemMatch? get _myMatch {
    final userId = _userId;
    if (userId == null) return null;
    for (final match in _matching.visibleMatches) {
      if (match.foundItemId != _item.id ||
          match.status == MatchStatus.claimed) {
        continue;
      }
      final lost = _matching.itemById(match.lostItemId);
      if (lost != null &&
          lost.isOwnedBy(userId) &&
          lost.status == ReportStatus.active) {
        return match;
      }
    }
    return null;
  }

  void _reloadItem() {
    setState(() => _item = _repository.findById(_item.id) ?? _item);
  }

  Future<void> _submitClaim(ItemMatch match) async {
    _matching.markViewed(match.id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ClaimSubmissionScreen(service: _matching, matchId: match.id),
      ),
    );
    if (!mounted) return;
    _reloadItem();
    if (_myClaim != null) {
      _showSnack('Klaim terkirim. Penemu akan meninjaunya.');
    }
  }

  Future<void> _openMyClaim(Claim claim) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ClaimReviewScreen(service: _matching, claimId: claim.id),
      ),
    );
    if (mounted) _reloadItem();
  }

  /// Buka form laporan yang terisi dari laporan ini (nama, kategori, warna,
  /// merek). Form Modul 1 menyimpan laporan & memicu matching.
  Future<void> _createReport({required bool isFound}) async {
    final created = await Navigator.pushNamed<Item>(
      context,
      AppRoutes.addReport,
      arguments: ReportFormArgs(isFound: isFound, prefillFrom: _item),
    );
    if (!mounted || created == null) return;
    _matching.refreshMatches();
    _reloadItem();
    if (isFound) {
      _showSnack(
        'Laporan temuan terkirim. Pelapor akan diberi tahu bila cocok.',
      );
    } else if (_myMatch != null) {
      _showSnack('Laporanmu cocok dengan barang ini. Ajukan klaim sekarang.');
    } else {
      _showSnack(
        'Laporan kehilangan terkirim. Kamu akan diberi tahu bila ada '
        'barang yang cocok.',
      );
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  /// Aksi utama di bawah layar; null = tanpa bilah bawah.
  DetailCta? _primaryAction(Item item, bool isOwner) {
    if (isOwner || _userId == null) return null;

    if (!item.isFound) {
      if (item.status != ReportStatus.active) return null;
      return (
        key: const Key('detail-report-found'),
        label: 'Saya menemukan barang ini',
        icon: Icons.volunteer_activism_outlined,
        hint:
            'Foto barangnya langsung. Nama, kategori, warna, dan merek '
            'sudah terisi dari laporan ini.',
        onPressed: () => _createReport(isFound: true),
      );
    }

    if (_myClaim case final claim?) {
      return (
        key: const Key('detail-view-claim'),
        label: 'Lihat status klaim',
        icon: Icons.fact_check_outlined,
        hint: switch (claim.status) {
          ClaimStatus.pending => 'Klaimmu sedang ditinjau penemu.',
          ClaimStatus.approved =>
            'Klaim disetujui. Atur penyerahan barang di halaman klaim.',
          ClaimStatus.rejected => 'Klaimmu ditolak oleh penemu.',
          ClaimStatus.cancelled => null,
        },
        onPressed: () => _openMyClaim(claim),
      );
    }

    if (item.status == ReportStatus.inVerification) {
      return (
        key: const Key('detail-claim-locked'),
        label: 'Sedang diverifikasi',
        icon: Icons.hourglass_top_rounded,
        hint: 'Barang ini sedang diklaim pengguna lain.',
        onPressed: null,
      );
    }
    if (item.status != ReportStatus.active) return null;

    if (_myMatch case final match?) {
      return (
        key: const Key('detail-claim'),
        label: 'Ajukan klaim',
        icon: Icons.verified_user_outlined,
        hint:
            'Cocok dengan laporan kehilanganmu. Siapkan ciri khusus '
            'barang untuk verifikasi.',
        onPressed: () => _submitClaim(match),
      );
    }
    return (
      key: const Key('detail-report-lost'),
      label: 'Ini milikku? Laporkan kehilangan',
      icon: Icons.search_rounded,
      hint:
          'Data barang ini sudah terisi. Lengkapi lokasi dan waktu hilang, '
          'lalu ajukan klaim bila cocok.',
      onPressed: () => _createReport(isFound: false),
    );
  }

  // ------------------------------------------------------------ Build

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final isOwner = _isOwner;
    final cta = _primaryAction(item, isOwner);

    // Ikon status bar putih di atas foto.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: ReportColors.surface,
        body: SingleChildScrollView(
          // Stack biasa: kartu putih digambar SETELAH foto, sehingga
          // lengkungnya menumpuk foto tanpa terpotong.
          child: Stack(
            children: [
              DetailHero(
                item: item,
                height: _heroHeight,
                photoIndex: _photoIndex,
                onPhotoChanged: (index) => setState(() => _photoIndex = index),
                onBack: () => Navigator.maybePop(context),
                onOpenMap: item.hasCoordinates ? _openMap : null,
                onOpenPhoto: (index) => openPhotoViewer(
                  context,
                  item: item,
                  initialIndex: index,
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top:
                      _heroHeight +
                      MediaQuery.paddingOf(context).top -
                      _sheetOverlap,
                ),
                child: _DetailSheet(children: _buildBody(item, isOwner)),
              ),
            ],
          ),
        ),
        bottomNavigationBar: cta == null ? null : DetailActionBar(cta: cta),
      ),
    );
  }

  List<Widget> _buildBody(Item item, bool isOwner) {
    final now = DateTime.now();
    final needsReminder = ReportRules.needsExpiryReminder(item, now);
    final isExpired = item.status == ReportStatus.expired;

    return [
      _buildTags(item),
      const SizedBox(height: 12),
      Text(
        item.nameItem,
        style: const TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: ReportColors.ink,
        ),
      ),
      const SizedBox(height: 8),
      DetailDescription(item.description),
      if (item.isFound && item.hasUnverifiedPhoto) ...[
        const SizedBox(height: 12),
        const ReportBanner(
          key: Key('detail-unverified-photo'),
          icon: Icons.photo_outlined,
          text:
              'Sebagian foto belum terverifikasi: tidak dapat dipastikan '
              'diambil langsung saat barang ditemukan.',
        ),
      ],
      if (item.closedReason case final reason?) ...[
        const SizedBox(height: 12),
        ReportBanner(
          tone: ReportBannerTone.success,
          icon: Icons.task_alt,
          text: 'Ditutup oleh pelapor: $reason',
        ),
      ],
      const SizedBox(height: 22),
      const DetailSectionTitle('Informasi barang'),
      DetailInfoCard(
        rows: _infoRows(item),
        onOpenMap: item.hasCoordinates ? _openMap : null,
      ),
      const SizedBox(height: 22),
      DetailSectionTitle(item.isFound ? 'Penemu' : 'Pelapor'),
      DetailReporterCard(
        name: isOwner ? 'Laporan kamu' : (item.reporter ?? 'Sivitas Unand'),
        isOwner: isOwner,
        lines: _reporterLines(item, isOwner),
      ),
      if (!isOwner && item.isFound && item.secretDetail != null) ...[
        const SizedBox(height: 14),
        const ReportBanner(
          tone: ReportBannerTone.info,
          icon: Icons.lock_outline,
          text:
              'Penemu menyimpan ciri rahasia barang ini. Saat mengajukan '
              'klaim, kamu akan diminta menyebutkannya.',
        ),
      ],
      if (isOwner) ...[
        if (item.secretDetail case final secret?) ...[
          const SizedBox(height: 14),
          DetailSecretCard(secret: secret),
        ],
        if (needsReminder || isExpired) ...[
          const SizedBox(height: 14),
          ReportBanner(
            key: const Key('detail-expiry-banner'),
            icon: Icons.timer_outlined,
            text: isExpired
                ? 'Laporan ini sudah kedaluwarsa dan tidak tampil ke '
                      'pengguna lain. Perpanjang agar aktif kembali.'
                : 'Laporan akan kedaluwarsa dalam '
                      '${ReportRules.daysUntilExpiry(item, now)} hari.',
          ),
        ],
        const SizedBox(height: 22),
        ..._buildOwnerActions(item, needsReminder || isExpired),
      ],
      const SizedBox(height: 24),
    ];
  }

  Widget _buildTags(Item item) {
    const categoryFg = ReportColors.green;
    const categoryBg = Color(0xFFE1F3E5);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ReportTag.type(item.isFound),
        if (item.status != ReportStatus.active)
          ReportTag(
            item.statusLabel,
            foreground: ReportColors.warn,
            background: ReportColors.warnTint,
          ),
        ReportTag(
          item.category,
          foreground: categoryFg,
          background: categoryBg,
        ),
        if (item.category2 case final category2?)
          ReportTag(category2, foreground: categoryFg, background: categoryBg),
      ],
    );
  }

  List<DetailInfoRow> _infoRows(Item item) {
    final keeping = detailKeepingLabel(item);
    return [
      (
        icon: Icons.place_outlined,
        label: item.isLocationApproximate ? 'Lokasi (perkiraan)' : 'Lokasi',
        value: item.location,
      ),
      (
        icon: Icons.schedule_rounded,
        label: item.isFound ? 'Waktu ditemukan' : 'Waktu hilang',
        value: DetailFormat.event(item.eventDate, item.eventEndDate),
      ),
      if (_filled(item.color))
        (
          icon: Icons.palette_outlined,
          label: 'Warna',
          value: item.color!.trim(),
        ),
      if (_filled(item.brand))
        (icon: Icons.sell_outlined, label: 'Merek', value: item.brand!.trim()),
      if (keeping.isNotEmpty)
        (
          icon: Icons.inventory_2_outlined,
          label: 'Barang sekarang',
          value: keeping,
        ),
    ];
  }

  List<String> _reporterLines(Item item, bool isOwner) {
    final lastEdit = item.editHistory.isEmpty ? null : item.editHistory.last;
    final expiresAt = item.expiresAt;
    return [
      if (item.createdAt case final created?)
        'Dilaporkan ${DetailFormat.dateTime(created)}',
      // Riwayat edit publik (anti "umpan lalu ganti"): hanya nama field.
      if (lastEdit != null)
        'Diubah ${item.editHistory.length}× · terakhir '
            '${DetailFormat.dateTime(lastEdit.at)} '
            '(${lastEdit.fields.join(', ')})',
      if (isOwner && expiresAt != null)
        item.status == ReportStatus.expired
            ? 'Kedaluwarsa sejak ${DetailFormat.date(expiresAt)}'
            : 'Berlaku hingga ${DetailFormat.date(expiresAt)}',
    ];
  }

  List<Widget> _buildOwnerActions(Item item, bool showExtend) {
    final userId = AppSession.userId;
    final verifying = item.status == ReportStatus.inVerification;
    final buttons = <Widget>[
      if (ReportRules.canExtend(item, userId) && showExtend)
        DetailActionButton(
          key: const Key('extend-report'),
          icon: Icons.update,
          label: 'Perpanjang ${ReportRules.expiryDays} hari',
          filled: true,
          onPressed: () => _apply(_actions.extend(context, item)),
        ),
      if (ReportRules.canEdit(item, userId))
        DetailActionButton(
          key: const Key('edit-report'),
          icon: Icons.edit_outlined,
          label: verifying ? 'Ubah laporan (sebagian)' : 'Ubah laporan',
          onPressed: _edit,
        ),
      if (ReportRules.canClose(item, userId))
        DetailActionButton(
          key: const Key('close-report'),
          icon: Icons.task_alt,
          label: item.isFound ? 'Tutup laporan' : 'Barang sudah ketemu',
          onPressed: () async => _apply(await _actions.close(context, item)),
        ),
      DetailActionButton(
        key: const Key('delete-report'),
        icon: Icons.delete_outline,
        label: 'Hapus laporan',
        danger: true,
        onPressed: ReportRules.canDelete(item, userId)
            ? () async => _apply(await _actions.delete(context, item))
            : null,
      ),
    ];
    return [
      const DetailSectionTitle('Kelola laporan'),
      for (final button in buttons) ...[button, const SizedBox(height: 10)],
      if (verifying)
        const Text(
          'Laporan tidak dapat dihapus atau ditutup selama klaim sedang '
          'diverifikasi. Selesaikan lewat menu Matching & Klaim.',
          style: TextStyle(fontSize: 12, color: ReportColors.muted),
        ),
    ];
  }

  static bool _filled(String? value) =>
      value != null && value.trim().isNotEmpty;
}

/// Kartu putih berujung lengkung yang menumpuk bagian bawah foto.
class _DetailSheet extends StatelessWidget {
  const _DetailSheet({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: ReportColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
