import 'dart:async';

import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/modules/matching_claim/screens/chat_screen.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';

class ClaimSubmissionScreen extends StatefulWidget {
  final MatchingService service;
  final String matchId;

  const ClaimSubmissionScreen({
    super.key,
    required this.service,
    required this.matchId,
  });

  @override
  State<ClaimSubmissionScreen> createState() => _ClaimSubmissionScreenState();
}

class _ClaimSubmissionScreenState extends State<ClaimSubmissionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _answersController = TextEditingController();
  final _reasonController = TextEditingController();
  final _evidenceController = TextEditingController();
  String? _errorMessage;

  @override
  void dispose() {
    _answersController.dispose();
    _reasonController.dispose();
    _evidenceController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    try {
      widget.service.submitClaim(
        matchId: widget.matchId,
        claimantId: AppSession.userId ?? '',
        emailVerified: AppSession.emailVerified,
        answers: _answersController.text,
        reason: _reasonController.text,
        evidence: _evidenceController.text,
      );
      Navigator.pop(context);
    } on StateError catch (error) {
      setState(() => _errorMessage = error.message);
    } catch (error) {
      setState(() => _errorMessage = 'Klaim gagal dikirim: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.service.matchById(widget.matchId);
    final found = match == null
        ? null
        : widget.service.itemById(match.foundItemId);
    final userId = AppSession.userId ?? '';
    final rejectedCount = found == null
        ? 0
        : widget.service.rejectedClaimCount(found.id, userId);
    final remaining = found == null
        ? MatchingService.maxClaimAttemptsPerItem
        : widget.service.remainingClaimAttempts(found.id, userId);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A5934),
        foregroundColor: Colors.white,
        title: Text(rejectedCount > 0 ? 'Ajukan Klaim Ulang' : 'Ajukan Klaim'),
      ),
      body: found == null
          ? const Center(child: Text('Laporan tidak ditemukan.'))
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    found.nameItem,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text('Ditemukan di ${found.location}'),
                  if (rejectedCount > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF59E0B)),
                      ),
                      child: Text(
                        'Kesempatan pengajuan ke-${rejectedCount + 1} dari '
                        '${MatchingService.maxClaimAttemptsPerItem} '
                        '(tersisa $remaining kesempatan). Tuliskan ciri fisik, '
                        'isi, atau tanda khusus barang secara lebih spesifik.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF92400E),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const _NoticeCard(
                    text:
                        'Jangan menuliskan nomor telepon, nomor identitas, atau '
                        'data sensitif. Jawaban dan bukti menjadi jejak '
                        'verifikasi permanen. Setelah klaim disetujui penemu, '
                        'chat resmi di dalam aplikasi akan terbuka otomatis.',
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Jawaban detail pembeda rahasia',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 7),
                  TextFormField(
                    key: const Key('claim-answers'),
                    controller: _answersController,
                    minLines: 2,
                    maxLines: 4,
                    validator: (value) =>
                        found.verificationDetails.isNotEmpty &&
                            (value == null || value.trim().isEmpty)
                        ? 'Jawaban detail pembeda wajib diisi'
                        : null,
                    decoration: const InputDecoration(
                      hintText:
                          'Jelaskan ciri khusus yang tidak tercantum di laporan',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Alasan kepemilikan',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 7),
                  TextFormField(
                    key: const Key('claim-reason'),
                    controller: _reasonController,
                    minLines: 2,
                    maxLines: 4,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Alasan kepemilikan wajib diisi'
                        : null,
                    decoration: const InputDecoration(
                      hintText: 'Jelaskan mengapa barang ini milik Anda',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Bukti pendukung (opsional)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 7),
                  TextFormField(
                    key: const Key('claim-evidence'),
                    controller: _evidenceController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Jelaskan bukti yang dapat ditunjukkan',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      key: const Key('claim-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    key: const Key('submit-claim'),
                    onPressed: _submit,
                    child: const Text('Kirim Klaim'),
                  ),
                ],
              ),
            ),
    );
  }
}

class ClaimReviewScreen extends StatefulWidget {
  final MatchingService service;
  final String claimId;

  const ClaimReviewScreen({
    super.key,
    required this.service,
    required this.claimId,
  });

  @override
  State<ClaimReviewScreen> createState() => _ClaimReviewScreenState();
}

class _ClaimReviewScreenState extends State<ClaimReviewScreen> {
  String? _errorMessage;
  bool _loadingRemote = false;

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  Future<void> _ensureLoaded() async {
    final existing = widget.service.claimById(widget.claimId);
    final hasItems = existing != null &&
        widget.service.itemById(existing.foundItemId) != null;
    if (hasItems || !ApiClient.instance.isConfigured) return;
    setState(() => _loadingRemote = true);
    try {
      await AppData.repository.fetchItems(viewerId: AppSession.userId);
      await widget.service.syncFromServer();
    } catch (_) {}
    if (mounted) setState(() => _loadingRemote = false);
  }

  Future<void> _retryClaim(Claim claim) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ClaimSubmissionScreen(
          service: widget.service,
          matchId: claim.matchId,
        ),
      ),
    );
    if (!mounted) return;
    final newest = widget.service.openClaimForUser(
      claim.foundItemId,
      AppSession.userId ?? '',
    );
    if (newest != null && newest.id != claim.id) {
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ClaimReviewScreen(service: widget.service, claimId: newest.id),
        ),
      );
      return;
    }
    setState(() {});
  }

  void _decide(bool approve) {
    try {
      widget.service.decideClaim(
        claimId: widget.claimId,
        ownerId: AppSession.userId ?? '',
        approve: approve,
      );
      setState(() => _errorMessage = null);
    } on StateError catch (error) {
      setState(() => _errorMessage = error.message);
    }
  }

  void _cancelClaim(Claim claim) {
    try {
      widget.service.cancelClaim(
        claimId: claim.id,
        claimantId: AppSession.userId ?? '',
      );
      setState(() => _errorMessage = null);
    } on StateError catch (error) {
      setState(() => _errorMessage = error.message);
    }
  }

  Future<void> _confirmResolution(Claim claim) async {
    try {
      await widget.service.confirmResolution(
        claimId: claim.id,
        userId: AppSession.userId ?? '',
      );
      if (!mounted) return;
      setState(() => _errorMessage = null);
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Konfirmasi gagal disimpan. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  Future<void> _openChat(Claim claim) async {
    await Navigator.pushNamed<void>(
      context,
      AppRoutes.chat,
      arguments: (service: widget.service, claimId: claim.id),
    );
    if (mounted) setState(() {});
  }

  Future<void> _revokeApproval(Claim claim) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan Persetujuan Klaim?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Gunakan opsi ini jika pengklaim terindikasi menipu atau '
              'memeras. Laporan barang temuan akan dibuka kembali untuk '
              'pemilik asli lain, dan riwayat chat tetap tersimpan permanen '
              'sebagai bukti pelaporan.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('revoke-reason-input'),
              controller: controller,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                hintText: 'mis. Pengklaim tidak bisa menunjukkan bukti asli',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Kembali'),
          ),
          FilledButton(
            key: const Key('confirm-revoke-approval'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Batalkan & Buka Ulang'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;
    try {
      widget.service.revokeApprovedClaim(
        claimId: claim.id,
        ownerId: AppSession.userId ?? '',
        reason: reason,
      );
      setState(() => _errorMessage = null);
    } on StateError catch (error) {
      setState(() => _errorMessage = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final claim = widget.service.claimById(widget.claimId);
    final found = claim == null
        ? null
        : widget.service.itemById(claim.foundItemId);
    final match = claim == null
        ? null
        : widget.service.matchById(claim.matchId);
    final lost = match == null
        ? null
        : widget.service.itemById(match.lostItemId);
    if (claim == null || found == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A5934),
          foregroundColor: Colors.white,
          title: const Text('Detail Klaim'),
        ),
        body: Center(
          child: _loadingRemote
              ? const CircularProgressIndicator()
              : const Text('Klaim tidak ditemukan.'),
        ),
      );
    }
    final userId = AppSession.userId ?? '';
    final isOwner = userId == found.ownerId;
    final isClaimant = userId == claim.claimantId;
    final isParticipant = isOwner || isClaimant;
    final bothConfirmed =
        claim.claimantConfirmedResolution && claim.ownerConfirmedResolution;
    final remainingAttempts =
        widget.service.remainingClaimAttempts(found.id, userId);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A5934),
        foregroundColor: Colors.white,
        title: const Text('Verifikasi Klaim'),
        actions: [
          if (isParticipant)
            IconButton(
              key: const Key('claim-report-user'),
              tooltip: 'Laporkan pengguna',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showReportUserAbuseSheet(
                context,
                service: widget.service,
                claimId: claim.id,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(found.nameItem, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            lost != null
                ? 'Pasangan laporan hilang: ${lost.nameItem}'
                : 'Lokasi ditemukan: ${found.location}',
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(label: Text(_statusLabel(claim.status))),
          ),
          const SizedBox(height: 8),
          AntiExtortionBanner(
            onReportTap: isParticipant
                ? () => showReportUserAbuseSheet(
                    context,
                    service: widget.service,
                    claimId: claim.id,
                  )
                : null,
          ),
          if (claim.status == ClaimStatus.pending && isOwner) ...[
            const SizedBox(height: 10),
            const _NoticeCard(
              text:
                  'Detail pembeda tersimpan privat dan hanya ditampilkan '
                  'kepada pemilik laporan saat verifikasi klaim.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Detail pembeda rahasia milik laporan:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            for (final detail in found.verificationDetails)
              ListTile(
                dense: true,
                leading: const Icon(Icons.lock_outline),
                title: Text(detail),
              ),
          ],
          _DataSection(
            title: 'Jawaban pengklaim',
            value: claim.answers.isEmpty ? 'Tidak diisi' : claim.answers,
          ),
          _DataSection(title: 'Alasan kepemilikan', value: claim.reason),
          _DataSection(
            title: 'Bukti pendukung',
            value: claim.evidence.isEmpty
                ? 'Tidak ada bukti tambahan'
                : claim.evidence,
          ),
          const SizedBox(height: 10),
          const _NoticeCard(
            text:
                'Temui pihak lain di area kampus yang ramai. Untuk HP, dompet, '
                'dan dokumen, utamakan serah terima melalui Pos Keamanan / TU '
                'agar petugas dapat membantu verifikasi identitas.',
          ),
          if (claim.status == ClaimStatus.pending) ...[
            const SizedBox(height: 10),
            const _NoticeCard(
              text:
                  'Chat serah terima di dalam aplikasi masih terkunci dan '
                  'baru terbuka setelah penemu menyetujui verifikasi klaim ini '
                  '(tanpa pertukaran nomor pribadi/WhatsApp).',
            ),
          ],
          if (claim.status == ClaimStatus.pending && isOwner) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _decide(false),
                    child: const Text('Tolak klaim'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _decide(true),
                    child: const Text('Setujui klaim'),
                  ),
                ),
              ],
            ),
          ],
          if (claim.status == ClaimStatus.pending && isClaimant) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _cancelClaim(claim),
              child: const Text('Batalkan klaim'),
            ),
          ],
          if (claim.status == ClaimStatus.approved) ...[
            const SizedBox(height: 14),
            ValueListenableBuilder<int>(
              valueListenable: widget.service.chatChanges,
              builder: (context, _, _) {
                final count = widget.service.commentsFor(claim.id).length;
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF6EE7B7)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: Color(0xFF0A5934),
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Klaim Disetujui · Chat Serah Terima Aktif',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF064E3B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        count == 0
                            ? 'Koordinasikan lokasi & waktu serah terima melalui '
                                  'chat resmi di dalam aplikasi. Riwayat pesan '
                                  'tidak dapat dihapus.'
                            : '$count pesan tercatat permanen di ruang chat.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF065F46),
                        ),
                      ),
                      if (isParticipant) ...[
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          key: const Key('open-verified-chat'),
                          onPressed: () => _openChat(claim),
                          icon: const Icon(Icons.chat_bubble_outline_rounded),
                          label: Text(
                            count == 0
                                ? 'Buka Chat Serah Terima'
                                : 'Buka Chat Serah Terima ($count)',
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            Text(
              bothConfirmed
                  ? 'Serah terima telah dikonfirmasi kedua pihak. Laporan selesai.'
                  : 'Konfirmasi hanya setelah barang benar-benar diserahkan. '
                        'Status selesai setelah kedua pihak mengonfirmasi.',
            ),
            const SizedBox(height: 8),
            if ((isClaimant && !claim.claimantConfirmedResolution) ||
                (isOwner && !claim.ownerConfirmedResolution))
              FilledButton.icon(
                onPressed: () => _confirmResolution(claim),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text('Konfirmasi barang diserahkan'),
              ),
            const SizedBox(height: 6),
            Text(
              'Konfirmasi pengklaim: '
              '${claim.claimantConfirmedResolution ? 'Ya' : 'Belum'} · '
              'pemilik: ${claim.ownerConfirmedResolution ? 'Ya' : 'Belum'}',
            ),
            if (isOwner && !bothConfirmed) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('revoke-approved-claim'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB91C1C),
                  side: const BorderSide(color: Color(0xFFB91C1C)),
                ),
                onPressed: () => _revokeApproval(claim),
                icon: const Icon(Icons.gpp_maybe_outlined),
                label: const Text('Batalkan persetujuan (indikasi penipuan)'),
              ),
            ],
          ],
          if (claim.status == ClaimStatus.rejected && isClaimant) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: remainingAttempts > 0
                    ? const Color(0xFFFFFBEB)
                    : const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: remainingAttempts > 0
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFFFCA5A5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    remainingAttempts > 0
                        ? 'Klaim Belum Disetujui · Sisa $remainingAttempts dari '
                              '${MatchingService.maxClaimAttemptsPerItem} Kesempatan'
                        : 'Kesempatan Pengajuan Klaim Habis (3/3)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: remainingAttempts > 0
                          ? const Color(0xFF92400E)
                          : const Color(0xFF991B1B),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    remainingAttempts > 0
                        ? ' Anda masih dapat mengajukan klaim ulang dengan '
                              'menjelaskan karakteristik barang yang lebih spesifik.'
                        : 'Anda telah mencapai batas 3 kali pengajuan klaim '
                              'untuk barang temuan ini.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  if (remainingAttempts > 0 &&
                      found.status == ReportStatus.active &&
                      widget.service.openClaimForUser(found.id, userId) ==
                          null) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const Key('retry-rejected-claim'),
                      onPressed: () => _retryClaim(claim),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        'Ajukan Klaim Ulang (Sisa $remainingAttempts)',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (claim.status == ClaimStatus.rejected &&
              isParticipant &&
              widget.service.commentsFor(claim.id).isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('open-audit-chat'),
              onPressed: () => _openChat(claim),
              icon: const Icon(Icons.history_edu_outlined),
              label: const Text('Lihat Arsip Riwayat Chat (Bukti Audit)'),
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _DataSection extends StatelessWidget {
  final String title;
  final String value;

  const _DataSection({required this.title, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(value),
      ],
    ),
  );
}

class _NoticeCard extends StatelessWidget {
  final String text;

  const _NoticeCard({required this.text});

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Padding(padding: const EdgeInsets.all(12), child: Text(text)),
  );
}

String _statusLabel(ClaimStatus status) {
  switch (status) {
    case ClaimStatus.pending:
      return 'Status: Menunggu verifikasi';
    case ClaimStatus.approved:
      return 'Status: Disetujui';
    case ClaimStatus.rejected:
      return 'Status: Ditolak';
    case ClaimStatus.cancelled:
      return 'Status: Dibatalkan';
  }
}

class MatchDetailScreen extends StatefulWidget {
  const MatchDetailScreen({
    super.key,
    required this.service,
    required this.matchId,
  });

  final MatchingService service;
  final String matchId;

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  bool _loading = false;

  String get _userId => AppSession.userId ?? '';

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  Future<void> _ensureLoaded() async {
    final existing = widget.service.matchById(widget.matchId);
    final ready = existing != null &&
        widget.service.itemById(existing.lostItemId) != null &&
        widget.service.itemById(existing.foundItemId) != null;
    if (ready) {
      widget.service.markViewed(existing.id);
      return;
    }
    if (!ApiClient.instance.isConfigured) return;
    setState(() => _loading = true);
    try {
      await AppData.repository.fetchItems(viewerId: _userId);
      await widget.service.syncFromServer();
      widget.service.refreshMatches();
      final loaded = widget.service.matchById(widget.matchId);
      if (loaded != null) widget.service.markViewed(loaded.id);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _handleAction(ItemMatch match, Item found) async {
    final open = widget.service.openClaimForUser(found.id, _userId);
    if (open != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ClaimReviewScreen(service: widget.service, claimId: open.id),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    if (found.ownerId == _userId) {
      final incoming = widget.service.claimsForOwner(_userId).where(
            (c) => c.foundItemId == found.id,
          );
      if (incoming.isNotEmpty) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ClaimReviewScreen(
              service: widget.service,
              claimId: incoming.first.id,
            ),
          ),
        );
        if (mounted) setState(() {});
        return;
      }
      await Navigator.pushNamed<void>(context, AppRoutes.detail, arguments: found);
      return;
    }
    if (widget.service.remainingClaimAttempts(found.id, _userId) <= 0) {
      final latest = widget.service.latestClaimForUser(found.id, _userId);
      if (latest != null) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) =>
                ClaimReviewScreen(service: widget.service, claimId: latest.id),
          ),
        );
      }
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ClaimSubmissionScreen(service: widget.service, matchId: match.id),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _scoreRow(String label, double value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0.0, 1.0),
              minHeight: 8,
              color: const Color(0xFF0A5934),
              backgroundColor: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              '${value.toStringAsFixed(0)}%',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.service.matchById(widget.matchId);
    final lost = match == null ? null : widget.service.itemById(match.lostItemId);
    final found =
        match == null ? null : widget.service.itemById(match.foundItemId);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A5934),
        foregroundColor: Colors.white,
        title: const Text('Detail Kecocokan'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (match == null || lost == null || found == null)
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Data kecocokan spesifik tidak ditemukan atau laporan sudah ditutup.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD1FAE5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: match.score >=
                                      MatchingService.highMatchThreshold
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${match.score.toStringAsFixed(0)}% Cocok',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: match.score >=
                                        MatchingService.highMatchThreshold
                                    ? const Color(0xFF065F46)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (match.score >= MatchingService.highMatchThreshold)
                            const Chip(
                              label: Text('Kecocokan tinggi'),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _scoreRow('Teks', match.textScore),
                      _scoreRow('Lokasi', match.locationScore),
                      _scoreRow('Waktu', match.timeScore),
                      Text(
                        'Pengali kategori ×${match.categoryMultiplier.toStringAsFixed(1)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _PairedReportTile(
                  badge: 'Laporan Kehilangan',
                  badgeBg: const Color(0xFFFEE2E2),
                  badgeFg: const Color(0xFFB91C1C),
                  item: lost,
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.detail,
                    arguments: lost,
                  ),
                ),
                const SizedBox(height: 10),
                _PairedReportTile(
                  badge: 'Laporan Penemuan',
                  badgeBg: const Color(0xFFDCFCE7),
                  badgeFg: const Color(0xFF065F46),
                  item: found,
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.detail,
                    arguments: found,
                  ),
                ),
                const SizedBox(height: 18),
                Builder(
                  builder: (context) {
                    final isFinder = found.ownerId == _userId;
                    final openClaim =
                        widget.service.openClaimForUser(found.id, _userId);
                    final remaining = widget.service.remainingClaimAttempts(
                      found.id,
                      _userId,
                    );
                    final incoming = widget.service
                        .claimsForOwner(_userId)
                        .where((c) => c.foundItemId == found.id)
                        .toList();

                    if (isFinder) {
                      return FilledButton.icon(
                        onPressed: () => _handleAction(match, found),
                        icon: Icon(
                          incoming.isNotEmpty
                              ? Icons.fact_check_outlined
                              : Icons.visibility_outlined,
                        ),
                        label: Text(
                          incoming.isNotEmpty
                              ? 'Tinjau Klaim Masuk (${incoming.length})'
                              : 'Lihat Detail Laporan Temuan Saya',
                        ),
                      );
                    }
                    if (openClaim != null) {
                      return FilledButton.icon(
                        onPressed: () => _handleAction(match, found),
                        icon: const Icon(Icons.forum_outlined),
                        label: const Text('Buka Status Klaim & Serah Terima'),
                      );
                    }
                    if (remaining <= 0) {
                      return OutlinedButton.icon(
                        onPressed: () => _handleAction(match, found),
                        icon: const Icon(Icons.block_outlined),
                        label: const Text(
                          'Kesempatan Klaim Habis (Lihat Riwayat)',
                        ),
                      );
                    }
                    return FilledButton.icon(
                      onPressed: found.status == ReportStatus.active
                          ? () => _handleAction(match, found)
                          : null,
                      icon: const Icon(Icons.assignment_outlined),
                      label: Text(
                        remaining < MatchingService.maxClaimAttemptsPerItem
                            ? 'Ajukan Klaim Ulang (Sisa $remaining)'
                            : 'Ajukan Klaim Barang Ini',
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class _PairedReportTile extends StatelessWidget {
  const _PairedReportTile({
    required this.badge,
    required this.badgeBg,
    required this.badgeFg,
    required this.item,
    required this.onTap,
  });

  final String badge;
  final Color badgeBg;
  final Color badgeFg;
  final Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.nameItem,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFF64748B)),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                '${item.location} · ${item.category}',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
