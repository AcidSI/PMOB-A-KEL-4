import 'package:flutter/material.dart';

import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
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
    return Scaffold(
      appBar: AppBar(title: const Text('Ajukan Klaim')),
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

  void _confirmResolution(Claim claim) {
    try {
      widget.service.confirmResolution(
        claimId: claim.id,
        userId: AppSession.userId ?? '',
      );
      setState(() => _errorMessage = null);
    } on StateError catch (error) {
      setState(() => _errorMessage = error.message);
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
    if (claim == null || found == null || lost == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detail Klaim')),
        body: const Center(child: Text('Klaim tidak ditemukan.')),
      );
    }
    final userId = AppSession.userId ?? '';
    final isOwner = userId == found.ownerId;
    final isClaimant = userId == claim.claimantId;
    final isParticipant = isOwner || isClaimant;
    final bothConfirmed =
        claim.claimantConfirmedResolution && claim.ownerConfirmedResolution;

    return Scaffold(
      appBar: AppBar(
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
          Text('Pasangan laporan hilang: ${lost.nameItem}'),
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
