import 'dart:async';

import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/matching_claim/screens/claim_screens.dart';

class MatchingScreen extends StatefulWidget {
  final MatchingService service;

  const MatchingScreen({super.key, required this.service});

  @override
  State<MatchingScreen> createState() => _MatchingScreenState();
}

class _MatchingScreenState extends State<MatchingScreen> {
  String get _userId => AppSession.userId ?? '';
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    widget.service.refreshMatches();
    unawaited(_syncRemote());
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_syncRemote());
    });
  }

  Future<void> _syncRemote() async {
    if (ApiClient.instance.isConfigured) {
      try {
        await AppData.repository.fetchItems(viewerId: _userId);
      } catch (_) {}
      await widget.service.syncFromServer();
    }
    widget.service.refreshMatches();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _openClaim(Claim claim) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ClaimReviewScreen(service: widget.service, claimId: claim.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openMatch(ItemMatch match) async {
    final openClaim =
        widget.service.openClaimForUser(match.foundItemId, _userId);
    if (openClaim != null) {
      await _openClaim(openClaim);
      return;
    }

    if (widget.service.remainingClaimAttempts(match.foundItemId, _userId) <=
        0) {
      final lastRejected =
          widget.service.latestClaimForUser(match.foundItemId, _userId);
      if (lastRejected != null) {
        await _openClaim(lastRejected);
      }
      return;
    }

    widget.service.markViewed(match.id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ClaimSubmissionScreen(service: widget.service, matchId: match.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openMatchDetail(ItemMatch match) async {
    widget.service.markViewed(match.id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            MatchDetailScreen(service: widget.service, matchId: match.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openNotificationTarget(ModuleNotification notification) async {
    widget.service.markNotificationRead(notification.id);
    setState(() {});
    final claimId = notification.claimId;
    final matchId = notification.matchId;
    final itemId = notification.itemId;

    if (claimId != null && claimId.isNotEmpty) {
      if (notification.title.toLowerCase().contains('chat')) {
        await Navigator.pushNamed<void>(
          context,
          AppRoutes.chat,
          arguments: (service: widget.service, claimId: claimId),
        );
      } else {
        await Navigator.pushNamed<void>(
          context,
          AppRoutes.claimDetail,
          arguments: (service: widget.service, claimId: claimId),
        );
      }
      if (mounted) setState(() {});
      return;
    }
    if (matchId != null && matchId.isNotEmpty) {
      await Navigator.pushNamed<void>(
        context,
        AppRoutes.matchDetail,
        arguments: (service: widget.service, matchId: matchId),
      );
      if (mounted) setState(() {});
      return;
    }
    if (itemId != null && itemId.isNotEmpty) {
      await Navigator.pushNamed<void>(
        context,
        AppRoutes.detail,
        arguments: itemId,
      );
      if (mounted) setState(() {});
    }
  }

  void _dismiss(ItemMatch match) {
    try {
      widget.service.dismissMatch(match.id, _userId);
      setState(() {});
    } on StateError catch (error) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A5934),
          foregroundColor: Colors.white,
          title: const Text(
            'Matching & Klaim',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          actions: [
            IconButton(
              tooltip: 'Perbarui kecocokan',
              onPressed: () {
                unawaited(_syncRemote());
              },
              icon: const Icon(Icons.refresh, color: Colors.white),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xCCFFFFFF),
            indicatorColor: Color(0xFFF5B700),
            indicatorWeight: 3,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            unselectedLabelStyle: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 13.5,
            ),
            tabs: [
              Tab(text: 'Kecocokan'),
              Tab(text: 'Klaim & Serah Terima'),
              Tab(text: 'Notifikasi'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildMatches(),
            _buildClaimsAndHandover(),
            _buildNotifications(),
          ],
        ),
      ),
    );
  }

  Widget _buildMatches() {
    final matches = widget.service.visibleMatches.where((match) {
      final lost = widget.service.itemById(match.lostItemId);
      final found = widget.service.itemById(match.foundItemId);
      if (lost == null || found == null) return false;
      if (ItemRepository.isDirectClaimMirrorId(lost.id)) return false;
      return true;
    }).toList();
    if (matches.isEmpty) {
      return const _EmptySection(
        icon: Icons.search_off,
        message:
            'Belum ada potensi kecocokan. Hasil baru dihitung otomatis setiap '
            'kali laporan kehilangan maupun laporan penemuan dibuat atau '
            'diperbarui.',
      );
    }
    return RefreshIndicator(
      onRefresh: _syncRemote,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _InfoBanner(
            icon: Icons.info_outline,
            message:
                'Kecocokan adalah kandidat, bukan bukti kepemilikan. '
                'Verifikasi tetap dilakukan oleh penemu laporan.',
          ),
          const SizedBox(height: 12),
          for (final match in matches) _matchCard(match),
        ],
      ),
    );
  }

  Widget _matchCard(ItemMatch match) {
    final lost = widget.service.itemById(match.lostItemId);
    final found = widget.service.itemById(match.foundItemId);
    if (lost == null || found == null) return const SizedBox.shrink();
    final canDismiss = lost.ownerId == _userId || found.ownerId == _userId;
    final openOwnClaim =
        widget.service.openClaimForUser(found.id, _userId);
    final hasOpenOwnClaim = openOwnClaim != null;
    final remaining = widget.service.remainingClaimAttempts(found.id, _userId);
    final rejectedCount =
        widget.service.rejectedClaimCount(found.id, _userId);
    final isClaimed = match.status == MatchStatus.claimed;
    final isFinder = found.ownerId == _userId;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openMatchDetail(match),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${match.score.toStringAsFixed(0)}% cocok',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: match.score >= MatchingService.highMatchThreshold
                            ? const Color(0xFF045436)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                  if (match.score >= MatchingService.highMatchThreshold)
                    const Chip(label: Text('Kecocokan tinggi')),
                ],
              ),
              Text('Hilang: ${lost.nameItem} · ${lost.location}'),
              const SizedBox(height: 4),
              Text('Ditemukan: ${found.nameItem} · ${found.location}'),
              if (!isFinder && !hasOpenOwnClaim && rejectedCount > 0) ...[
                const SizedBox(height: 6),
                Text(
                  remaining > 0
                      ? 'Klaim sebelumnya ditolak · Tersisa $remaining dari '
                            '${MatchingService.maxClaimAttemptsPerItem} kesempatan'
                      : 'Kesempatan pengajuan klaim telah habis (3/3)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: remaining > 0
                        ? const Color(0xFFB45309)
                        : const Color(0xFFB91C1C),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _ScoreBar(label: 'Teks', score: match.textScore),
              _ScoreBar(label: 'Lokasi', score: match.locationScore),
              _ScoreBar(label: 'Waktu', score: match.timeScore),
              Text(
                'Pengali kategori ×${match.categoryMultiplier.toStringAsFixed(1)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.icon(
                    onPressed: isFinder ||
                            (isClaimed && !hasOpenOwnClaim) ||
                            (!hasOpenOwnClaim && remaining <= 0)
                        ? null
                        : () => _openMatch(match),
                    icon: Icon(
                      hasOpenOwnClaim
                          ? Icons.forum_outlined
                          : Icons.assignment_outlined,
                    ),
                    label: Text(
                      hasOpenOwnClaim
                          ? 'Buka klaim'
                          : isClaimed
                          ? 'Klaim sedang ditinjau'
                          : remaining <= 0
                          ? 'Kesempatan klaim habis'
                          : rejectedCount > 0
                          ? 'Ajukan klaim ulang ($remaining sisa)'
                          : 'Ajukan klaim',
                    ),
                  ),
                  if (match.status != MatchStatus.claimed && canDismiss)
                    OutlinedButton.icon(
                      onPressed: () => _dismiss(match),
                      icon: const Icon(Icons.close),
                      label: const Text('Abaikan'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClaimsAndHandover() {
    final incoming = widget.service.claimsForOwner(_userId);
    final outgoing = widget.service.claimsForUser(_userId);
    if (incoming.isEmpty && outgoing.isEmpty) {
      return const _EmptySection(
        icon: Icons.inbox_outlined,
        message:
            'Belum ada riwayat klaim masuk maupun klaim yang Anda ajukan. '
            'Laporan yang sedang dalam proses chat dan serah terima akan '
            'muncul di sini.',
      );
    }
    return RefreshIndicator(
      onRefresh: _syncRemote,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (incoming.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Sebagai Penemu (Klaim Masuk & Serah Terima)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0A5934),
                ),
              ),
            ),
            for (final claim in incoming)
              _buildClaimTile(claim, isOwner: true),
            const SizedBox(height: 12),
          ],
          if (outgoing.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                'Sebagai Pemilik (Klaim Saya)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
            for (final claim in outgoing)
              _buildClaimTile(claim, isOwner: false),
          ],
        ],
      ),
    );
  }

  Widget _buildClaimTile(Claim claim, {required bool isOwner}) {
    final item = widget.service.itemById(claim.foundItemId);
    final bothConfirmed =
        claim.ownerConfirmedResolution && claim.claimantConfirmedResolution;
    final isResolved = item?.status == ReportStatus.resolved || bothConfirmed;
    final isApproved = claim.status == ClaimStatus.approved;
    final remaining = item == null
        ? 0
        : widget.service.remainingClaimAttempts(item.id, _userId);
    final canRetry = !isOwner &&
        claim.status == ClaimStatus.rejected &&
        remaining > 0 &&
        item?.status == ReportStatus.active &&
        widget.service.openClaimForUser(claim.foundItemId, _userId) == null;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isOwner
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isOwner ? 'Penemu' : 'Pengklaim',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isOwner
                          ? const Color(0xFF065F46)
                          : const Color(0xFF0369A1),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item?.nameItem ?? 'Laporan barang',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _claimStatusLabel(claim),
              style: const TextStyle(fontSize: 13, color: Color(0xFF334155)),
            ),
            if (isApproved && !isResolved) ...[
              const SizedBox(height: 4),
              Text(
                'Konfirmasi serah terima — Penemu: '
                '${claim.ownerConfirmedResolution ? "Sudah" : "Belum"} · '
                'Pemilik: ${claim.claimantConfirmedResolution ? "Sudah" : "Belum"}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF047857),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  onPressed: () => _openClaim(claim),
                  icon: Icon(
                    isApproved && !isResolved
                        ? Icons.handshake_outlined
                        : Icons.fact_check_outlined,
                    size: 18,
                  ),
                  label: Text(
                    claim.status == ClaimStatus.pending && isOwner
                        ? 'Verifikasi Klaim'
                        : isApproved && !isResolved
                        ? 'Verifikasi Serah Terima'
                        : 'Detail Klaim',
                  ),
                ),
                if (isApproved)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.pushNamed<void>(
                        context,
                        AppRoutes.chat,
                        arguments: (service: widget.service, claimId: claim.id),
                      );
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    label: Text(isResolved ? 'Arsip Chat' : 'Buka Chat'),
                  ),
                if (canRetry)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ClaimSubmissionScreen(
                            service: widget.service,
                            matchId: claim.matchId,
                          ),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text('Klaim Ulang ($remaining sisa)'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotifications() {
    final notifications = widget.service.notificationsFor(_userId);
    if (notifications.isEmpty) {
      return const _EmptySection(
        icon: Icons.notifications_none,
        message: 'Notifikasi kecocokan dan klaim akan muncul di sini.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final notification in notifications)
          Card(
            child: ListTile(
              leading: Icon(
                notification.isRead
                    ? Icons.notifications_none
                    : Icons.notifications_active_outlined,
                color: notification.isRead
                    ? Colors.grey
                    : Theme.of(context).colorScheme.primary,
              ),
              title: Text(notification.title),
              subtitle: Text(notification.message),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openNotificationTarget(notification),
            ),
          ),
      ],
    );
  }

  String _claimStatusLabel(Claim claim) {
    final found = widget.service.itemById(claim.foundItemId);
    final bothConfirmed =
        claim.ownerConfirmedResolution && claim.claimantConfirmedResolution;
    if (claim.status == ClaimStatus.approved &&
        (found?.status == ReportStatus.resolved || bothConfirmed)) {
      return 'Selesai diserahkan';
    }
    return switch (claim.status) {
      ClaimStatus.pending => 'Menunggu verifikasi penemu',
      ClaimStatus.approved => 'Disetujui · sedang proses chat & serah terima',
      ClaimStatus.rejected => 'Ditolak',
      ClaimStatus.cancelled => 'Dibatalkan',
    };
  }
}

class _ScoreBar extends StatelessWidget {
  final String label;
  final double score;

  const _ScoreBar({required this.label, required this.score});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 56, child: Text(label)),
          Expanded(
            child: LinearProgressIndicator(
              value: score / 100,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '${score.toStringAsFixed(0)}%',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  final IconData icon;
  final String message;

  const _InfoBanner({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF3EE),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF045436)),
        const SizedBox(width: 8),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
      ],
    ),
  );
}

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptySection({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 46, color: Colors.black38),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
