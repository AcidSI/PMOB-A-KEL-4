import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:find_it/core/widgets/app_snackbar.dart';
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
    _item = _repository.findById(widget.item.id) ?? widget.item;
  }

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
    setState(() {
      _item = updated;
      _photoIndex = 0;
    });
    AppSnack.success(context, 'Laporan berhasil diperbarui.');
  }

  void _openMap() => Navigator.pushNamed<void>(
    context,
    AppRoutes.mapDiscovery,
    arguments: _item,
  );

  String? get _userId => AppSession.userId;

  Claim? get _myOpenClaim {
    final userId = _userId;
    if (userId == null) return null;
    return _matching.openClaimForUser(_item.id, userId);
  }

  Claim? get _myClaim {
    final userId = _userId;
    if (userId == null) return null;
    return _matching.latestClaimForUser(_item.id, userId);
  }

  Claim? get _activeIncomingClaimForOwner {
    if (!_isOwner || !_item.isFound) return null;
    for (final claim in _matching.claims) {
      if (claim.foundItemId == _item.id &&
          (claim.status == ClaimStatus.pending ||
              claim.status == ClaimStatus.approved)) {
        return claim;
      }
    }
    return null;
  }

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

  Future<void> _claimDirectly() async {
    final userId = _userId;
    if (userId == null) return;
    if (!AppSession.emailVerified) {
      _showSnack(
        'Verifikasi email kampus dulu di halaman Profil agar bisa '
        'mengajukan klaim.',
      );
      return;
    }
    final limit = ReportRules.checkRateLimit(
      _repository.items,
      userId,
      DateTime.now(),
    );
    if (limit != null) {
      _showSnack(limit);
      return;
    }
    final proceed = await _confirmDirectClaim();
    if (!mounted || !proceed) return;

    final found = _item;
    final Item mirror;
    try {
      mirror = _repository.add(
        Item(
          id: 'rpt-claim-${DateTime.now().microsecondsSinceEpoch}',
          nameItem: found.nameItem,
          subtitle: 'Hilang di sekitar ${found.location}',
          description: found.description,
          location: found.location,
          isFound: false,
          category: found.category,
          category2: found.category2,
          eventDate: found.eventDate,
          color: found.color,
          brand: found.brand,
          reporter: 'Sivitas Unand (email terverifikasi)',
          ownerId: userId,
          isOwner: true,
          latitude: found.latitude,
          longitude: found.longitude,
          isLocationApproximate: true,
        ),
      );
    } on StateError catch (error) {
      _showSnack(error.message);
      return;
    }
    _matching.refreshMatches();

    ItemMatch? match;
    for (final candidate in _matching.matches) {
      if (candidate.lostItemId == mirror.id &&
          candidate.foundItemId == found.id) {
        match = candidate;
        break;
      }
    }
    if (match == null) {
      _removeMirror(mirror, userId);
      _showSnack(
        'Klaim langsung belum bisa diproses. Buat laporan kehilangan '
        'lengkap, lalu ajukan klaim dari kecocokan.',
      );
      return;
    }

    await _submitClaim(match);
    if (!mounted) return;
    if (_myOpenClaim == null) {
      _removeMirror(mirror, userId);
      _reloadItem();
    }
  }

  void _removeMirror(Item mirror, String userId) {
    try {
      _repository.softDelete(mirror.id, userId: userId);
    } on StateError {
    }
    _matching.refreshMatches();
  }

  Future<bool> _confirmDirectClaim() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: ReportColors.surface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ajukan klaim barang ini?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: ReportColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              for (final (icon, text) in const [
                (
                  Icons.lock_outline,
                  'Kamu akan diminta menyebutkan ciri khusus yang tidak '
                      'terlihat di foto. Penemu mencocokkannya sebelum '
                      'menyetujui.',
                ),
                (
                  Icons.description_outlined,
                  'Laporan kehilangan dibuat otomatis dari data barang ini '
                      'agar klaim tercatat. Laporan itu ikut selesai bersama '
                      'klaim, dan dihapus bila klaim tidak jadi dikirim.',
                ),
                (
                  Icons.gpp_maybe_outlined,
                  'Klaim palsu dapat membuat hak klaimmu ditangguhkan.',
                ),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: 20, color: ReportColors.green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          text,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: ReportColors.body,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              FilledButton(
                key: const Key('detail-claim-direct-confirm'),
                onPressed: () => Navigator.pop(sheetContext, true),
                child: const Text('Lanjut isi klaim'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext, false),
                child: const Text('Batal'),
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? false;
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

  void _showSnack(String message, {AppSnackType? type}) =>
      AppSnack.show(context, message, type: type);

  DetailCta? _primaryAction(Item item, bool isOwner) {
    if (isOwner || _userId == null) return null;

    if (!item.isFound) {
      if (item.status != ReportStatus.active) return null;
      return (
        key: const Key('detail-report-found'),
        label: 'Saya menemukan barang ini',
        icon: Icons.volunteer_activism_outlined,
        hint:
            'Cukup foto barangnya, lokasi ditemukan, dan di mana barang '
            'sekarang. Data barang sudah terisi dari laporan ini.',
        onPressed: () => _createReport(isFound: true),
      );
    }

    if (_myOpenClaim case final claim?) {
      return (
        key: const Key('detail-view-claim'),
        label: claim.status == ClaimStatus.approved
            ? 'Buka Chat & Serah Terima'
            : 'Lihat status klaim',
        icon: Icons.fact_check_outlined,
        hint: switch (claim.status) {
          ClaimStatus.pending => 'Klaimmu sedang ditinjau penemu.',
          ClaimStatus.approved =>
            'Klaim disetujui. Koordinasikan penyerahan & konfirmasi serah terima.',
          ClaimStatus.rejected => 'Klaimmu ditolak oleh penemu.',
          ClaimStatus.cancelled => null,
        },
        onPressed: () => _openMyClaim(claim),
      );
    }

    final userId = _userId!;
    final remaining = _matching.remainingClaimAttempts(item.id, userId);
    final rejectedCount = _matching.rejectedClaimCount(item.id, userId);

    if (rejectedCount > 0 && remaining <= 0) {
      final latest = _myClaim;
      return (
        key: const Key('detail-view-claim'),
        label: 'Kesempatan klaim habis (3/3)',
        icon: Icons.fact_check_outlined,
        hint: 'Lihat riwayat verifikasi klaim sebelumnya.',
        onPressed: latest == null ? null : () => _openMyClaim(latest),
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

    if (rejectedCount > 0 && _myClaim != null) {
      final prevClaim = _myClaim!;
      return (
        key: const Key('detail-claim-retry'),
        label: 'Ajukan klaim ulang (Sisa $remaining)',
        icon: Icons.refresh_rounded,
        hint:
            'Klaim sebelumnya ditolak. Jelaskan karakteristik barang secara '
            'lebih spesifik (sisa $remaining dari 3 kesempatan).',
        onPressed: () async {
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => ClaimSubmissionScreen(
                service: _matching,
                matchId: prevClaim.matchId,
              ),
            ),
          );
          if (mounted) _reloadItem();
        },
      );
    }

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
      key: const Key('detail-claim-direct'),
      label: 'Ini milikku, ajukan klaim',
      icon: Icons.verified_user_outlined,
      hint:
          'Sebutkan ciri khusus barang untuk diverifikasi penemu. Tidak '
          'perlu membuat laporan kehilangan.',
      onPressed: _claimDirectly,
    );
  }

  bool get _isAvailable =>
      _item.status != ReportStatus.removed &&
      (_item.status != ReportStatus.expired || _isOwner);

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final isOwner = _isOwner;
    if (!_isAvailable) return const _UnavailableReport();
    final cta = _primaryAction(item, isOwner);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: ReportColors.surface,
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DetailTopBar(
                  onBack: () => Navigator.maybePop(context),
                  onOpenMap: item.hasCoordinates ? _openMap : null,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: DetailPhotoBox(
                    item: item,
                    photoIndex: _photoIndex,
                    onPhotoChanged: (index) =>
                        setState(() => _photoIndex = index),
                    onOpenPhoto: (index) => openPhotoViewer(
                      context,
                      item: item,
                      initialIndex: index,
                    ),
                  ),
                ),
                _DetailSheet(children: _buildBody(item, isOwner)),
              ],
            ),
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
    final activeIncoming = _activeIncomingClaimForOwner;
    final buttons = <Widget>[
      if (activeIncoming != null)
        DetailActionButton(
          key: const Key('owner-open-active-claim'),
          icon: activeIncoming.status == ClaimStatus.approved
              ? Icons.handshake_outlined
              : Icons.fact_check_outlined,
          label: activeIncoming.status == ClaimStatus.approved
              ? 'Verifikasi Serah Terima & Chat'
              : 'Tinjau Klaim Masuk',
          filled: true,
          onPressed: () => _openMyClaim(activeIncoming),
        ),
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

class _DetailSheet extends StatelessWidget {
  const _DetailSheet({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ReportColors.surface,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _UnavailableReport extends StatelessWidget {
  const _UnavailableReport();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ReportColors.background,
      appBar: AppBar(
        backgroundColor: ReportColors.background,
        title: const Text('Detail laporan'),
      ),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.visibility_off_outlined,
                size: 52,
                color: ReportColors.muted,
              ),
              SizedBox(height: 12),
              Text(
                'Laporan tidak tersedia',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: ReportColors.ink,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Laporan ini sudah dihapus atau masa berlakunya habis.',
                textAlign: TextAlign.center,
                style: TextStyle(color: ReportColors.body),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailTopBar extends StatelessWidget {
  const _DetailTopBar({required this.onBack, this.onOpenMap});
  final VoidCallback onBack;
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Kembali',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            color: ReportColors.ink,
          ),
          const Expanded(
            child: Text(
              'Detail laporan',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ReportColors.ink,
              ),
            ),
          ),
          if (onOpenMap != null)
            IconButton(
              key: const Key('detail-open-map'),
              tooltip: 'Lihat di peta kampus',
              onPressed: onOpenMap,
              icon: const Icon(Icons.map_outlined),
              color: ReportColors.green,
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
