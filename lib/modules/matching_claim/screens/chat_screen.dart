import 'dart:async';

import 'package:flutter/material.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/core/widgets/app_snackbar.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

class AntiExtortionBanner extends StatelessWidget {
  const AntiExtortionBanner({super.key, this.onReportTap});

  final VoidCallback? onReportTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('anti-extortion-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.shield_outlined,
            color: Color(0xFFB45309),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pengembalian barang di Find!t gratis. Jangan mentransfer '
                  'uang atau menuruti permintaan tebusan. Seluruh percakapan '
                  'tercatat permanen dan tidak dapat dihapus.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Color(0xFF78350F),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (onReportTap != null) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: onReportTap,
                    child: const Text(
                      'Ada indikasi pemerasan? Laporkan pengguna →',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showReportUserAbuseSheet(
  BuildContext context, {
  required MatchingService service,
  required String claimId,
}) async {
  final userId = AppSession.userId ?? '';
  if (userId.isEmpty) return;

  final submitted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) => _AbuseReportSheet(
      service: service,
      claimId: claimId,
      reporterId: userId,
    ),
  );

  if (submitted == true && context.mounted) {
    AppSnack.show(
      context,
      'Laporan pengguna tercatat beserta bukti riwayat percakapan permanen.',
    );
  }
}

class _AbuseReportSheet extends StatefulWidget {
  const _AbuseReportSheet({
    required this.service,
    required this.claimId,
    required this.reporterId,
  });

  final MatchingService service;
  final String claimId;
  final String reporterId;

  @override
  State<_AbuseReportSheet> createState() => _AbuseReportSheetState();
}

class _AbuseReportSheetState extends State<_AbuseReportSheet> {
  AbuseReportReason _selected = AbuseReportReason.extortion;
  final _noteController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      widget.service.reportAbuse(
        claimId: widget.claimId,
        reporterId: widget.reporterId,
        reason: _selected,
        note: _noteController.text,
      );
      Navigator.pop(context, true);
    } on StateError catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Laporkan Pengguna',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Riwayat chat klaim ini otomatis dilampirkan sebagai bukti audit '
            'dan tidak dapat dihapus oleh pihak yang dilaporkan.',
            style: TextStyle(fontSize: 12.5, color: ReportColors.muted),
          ),
          const SizedBox(height: 12),
          RadioGroup<AbuseReportReason>(
            groupValue: _selected,
            onChanged: (value) {
              if (value != null) setState(() => _selected = value);
            },
            child: Column(
              children: [
                for (final reason in AbuseReportReason.values)
                  RadioListTile<AbuseReportReason>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: reason,
                    title: Text(
                      reason.label,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('abuse-report-note'),
            controller: _noteController,
            minLines: 2,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Kronologi singkat (opsional)',
              hintText: 'Jelaskan pesan atau tindakan yang melanggar aturan',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('submit-abuse-report'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _submit,
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Kirim Laporan Pelanggaran'),
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.service,
    required this.claimId,
  });

  final MatchingService service;
  final String claimId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _pollTimer;
  String? _errorMessage;
  bool _loadingRemote = false;

  @override
  void initState() {
    super.initState();
    _initSync();
    if (ApiClient.instance.isConfigured) {
      _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        unawaited(_pollUpdates());
      });
    }
  }

  Future<void> _initSync() async {
    if (!ApiClient.instance.isConfigured) return;
    final missing = widget.service.claimById(widget.claimId) == null;
    if (missing) setState(() => _loadingRemote = true);
    try {
      if (missing) {
        await AppData.repository.fetchItems(viewerId: AppSession.userId);
        await widget.service.syncFromServer();
      } else {
        await widget.service.syncCommentsFromServer(widget.claimId);
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingRemote = false);
  }

  Future<void> _pollUpdates() async {
    await widget.service.syncCommentsFromServer(widget.claimId);
    await widget.service.syncFromServer();
    if (mounted) setState(() {});
  }

  Future<void> _confirmHandover(Claim claim, bool isOwner) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          isOwner
              ? 'Konfirmasi Barang Diserahkan?'
              : 'Konfirmasi Barang Diterima?',
        ),
        content: Text(
          isOwner
              ? 'Pastikan barang benar-benar sudah diserahkan kepada pemilik yang telah diverifikasi. Laporan akan otomatis selesai setelah kedua pihak mengonfirmasi.'
              : 'Pastikan barang milik Anda sudah benar-benar diterima. Laporan akan otomatis selesai setelah kedua pihak mengonfirmasi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Belum'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ya, Konfirmasi'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.service.confirmResolution(
        claimId: claim.id,
        userId: AppSession.userId ?? '',
      );
      if (!mounted) return;
      setState(() => _errorMessage = null);
      AppSnack.success(context, 'Konfirmasi serah terima berhasil dicatat.');
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Konfirmasi gagal disimpan. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    try {
      widget.service.addComment(
        claimId: widget.claimId,
        senderId: AppSession.userId ?? '',
        message: text,
      );
      _messageController.clear();
      setState(() => _errorMessage = null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } on StateError catch (e) {
      setState(() => _errorMessage = e.message);
    }
  }

  String _formatTime(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final claim = widget.service.claimById(widget.claimId);
    final found =
        claim == null ? null : widget.service.itemById(claim.foundItemId);

    if (claim == null || found == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0A5934),
          foregroundColor: Colors.white,
          title: const Text('Chat Serah Terima'),
        ),
        body: Center(
          child: _loadingRemote
              ? const CircularProgressIndicator()
              : const Text('Data klaim tidak ditemukan.'),
        ),
      );
    }

    final currentUserId = AppSession.userId ?? '';
    final isOwner = currentUserId == found.ownerId;
    final isClaimant = currentUserId == claim.claimantId;
    final isParticipant = isClaimant || isOwner;
    final isApproved = claim.status == ClaimStatus.approved;
    final isRejectedOrCancelled =
        claim.status == ClaimStatus.rejected ||
        claim.status == ClaimStatus.cancelled;
    final bothConfirmed =
        claim.claimantConfirmedResolution && claim.ownerConfirmedResolution;
    final isResolved = found.status == ReportStatus.resolved || bothConfirmed;
    final canViewChat = isApproved || isRejectedOrCancelled;
    final hasCurrentUserConfirmed = isOwner
        ? claim.ownerConfirmedResolution
        : claim.claimantConfirmedResolution;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A5934),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chat Serah Terima', style: TextStyle(fontSize: 16)),
            Text(
              found.nameItem,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          if (isParticipant)
            IconButton(
              tooltip: 'Detail klaim & verifikasi serah terima',
              icon: const Icon(Icons.assignment_turned_in_outlined),
              onPressed: () async {
                await Navigator.pushNamed<void>(
                  context,
                  AppRoutes.claimDetail,
                  arguments: (service: widget.service, claimId: claim.id),
                );
                if (mounted) setState(() {});
              },
            ),
          if (isParticipant)
            IconButton(
              key: const Key('chat-report-user'),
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
      body: !isParticipant
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Hanya penemu dan pemilik barang yang terverifikasi yang '
                  'dapat mengakses percakapan ini.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : !canViewChat
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 56,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Chat Belum Terbuka',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ruang chat hanya aktif setelah penemu memverifikasi '
                      'dan menyetujui klaim atas "${found.nameItem}".',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF475569)),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: AntiExtortionBanner(
                    onReportTap: () => showReportUserAbuseSheet(
                      context,
                      service: widget.service,
                      claimId: claim.id,
                    ),
                  ),
                ),
                if (isApproved && !isResolved)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF6EE7B7)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.handshake_outlined,
                            color: Color(0xFF0A5934),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Verifikasi Serah Terima Barang',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF064E3B),
                                  ),
                                ),
                                Text(
                                  'Penemu: ${claim.ownerConfirmedResolution ? "Sudah" : "Belum"} · '
                                  'Pemilik: ${claim.claimantConfirmedResolution ? "Sudah" : "Belum"}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF047857),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (!hasCurrentUserConfirmed)
                            FilledButton(
                              key: const Key('chat-confirm-handover'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF0A5934),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              onPressed: () => _confirmHandover(claim, isOwner),
                              child: Text(
                                isOwner ? 'Konfirmasi Serah' : 'Konfirmasi Terima',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            )
                          else
                            const Chip(
                              label: Text(
                                'Menunggu Pihak Lain',
                                style: TextStyle(fontSize: 10.5),
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: ValueListenableBuilder<int>(
                    valueListenable: widget.service.chatChanges,
                    builder: (context, _, _) {
                      final messages = widget.service.commentsFor(claim.id);
                      if (messages.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Klaim telah diverifikasi. Sepakati waktu & '
                              'titik serah terima di area ramai kampus atau '
                              'Pos Keamanan / TU melalui chat ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          ),
                        );
                      }
                      return ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final msg = messages[index];
                          final isMe = msg.senderId == currentUserId;
                          final senderRole = msg.senderId == found.ownerId
                              ? 'Penemu Barang'
                              : 'Pengklaim Barang';
                          return Align(
                            alignment: isMe
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * 0.78,
                              ),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isMe
                                    ? const Color(0xFF0A5934)
                                    : Colors.white,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(14),
                                  topRight: const Radius.circular(14),
                                  bottomLeft: Radius.circular(isMe ? 14 : 4),
                                  bottomRight: Radius.circular(isMe ? 4 : 14),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x0F000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isMe ? 'Anda ($senderRole)' : senderRole,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isMe
                                          ? const Color(0xFFBBF7D0)
                                          : const Color(0xFF0A5934),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    msg.message,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: isMe
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.lock_clock_outlined,
                                        size: 11,
                                        color: isMe
                                            ? Colors.white60
                                            : Colors.black45,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${_formatTime(msg.createdAt)} · permanen',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: isMe
                                              ? Colors.white70
                                              : Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (isResolved || isRejectedOrCancelled)
                  Container(
                    width: double.infinity,
                    color: isRejectedOrCancelled
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFDCFCE7),
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      isRejectedOrCancelled
                          ? 'Persetujuan klaim telah dibatalkan. Chat ditutup, '
                              'namun seluruh riwayat percakapan tetap tersimpan '
                              'permanen sebagai bukti pelaporan.'
                          : 'Barang telah dikonfirmasi selesai. Riwayat '
                              'percakapan diarsipkan permanen dan tidak dapat '
                              'dihapus.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: isRejectedOrCancelled
                            ? const Color(0xFF991B1B)
                            : const Color(0xFF166534),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  SafeArea(
                    top: false,
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('chat-message-input'),
                                  controller: _messageController,
                                  minLines: 1,
                                  maxLines: 6,
                                  maxLength: 2000,
                                  keyboardType: TextInputType.multiline,
                                  textInputAction: TextInputAction.newline,
                                  buildCounter:
                                      (
                                        _, {
                                        required currentLength,
                                        required isFocused,
                                        maxLength,
                                      }) => null,
                                  decoration: InputDecoration(
                                    hintText:
                                        'Tulis pesan kesepakatan titik temu...',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                key: const Key('chat-send-button'),
                                tooltip: 'Kirim pesan',
                                onPressed: _sendMessage,
                                icon: const Icon(Icons.send_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Pesan tercatat permanen & tidak dapat dihapus.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class ChatHistoryScreen extends StatefulWidget {
  const ChatHistoryScreen({super.key, this.service});

  final MatchingService? service;

  @override
  State<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends State<ChatHistoryScreen> {
  MatchingService get _matching => widget.service ?? AppData.matchingService;

  @override
  void initState() {
    super.initState();
    unawaited(_sync());
  }

  Future<void> _sync() async {
    if (!ApiClient.instance.isConfigured) return;
    try {
      await AppData.repository.fetchItems(viewerId: AppSession.userId);
      await _matching.syncFromServer();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final matching = _matching;
    final userId = AppSession.userId ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A5934),
        foregroundColor: Colors.white,
        title: const Text('Riwayat Chat & Serah Terima'),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: matching.chatChanges,
        builder: (context, _, _) {
          final entries = <({Claim claim, Item found, List<ClaimComment> msgs})>[];
          for (final claim in matching.claims) {
            final found = matching.itemById(claim.foundItemId);
            if (found == null) continue;
            final isParticipant =
                claim.claimantId == userId || found.ownerId == userId;
            if (!isParticipant) continue;
            final msgs = matching.commentsFor(claim.id);
            if (claim.status == ClaimStatus.approved || msgs.isNotEmpty) {
              entries.add((claim: claim, found: found, msgs: msgs));
            }
          }
          entries.sort((a, b) {
            final ta = a.msgs.isNotEmpty
                ? a.msgs.last.createdAt
                : (a.claim.decidedAt ?? a.claim.createdAt);
            final tb = b.msgs.isNotEmpty
                ? b.msgs.last.createdAt
                : (b.claim.decidedAt ?? b.claim.createdAt);
            return tb.compareTo(ta);
          });

          if (entries.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 56,
                      color: Color(0xFF94A3B8),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Belum ada riwayat chat',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Ruang chat baru tersedia setelah penemu memverifikasi '
                      'dan menyetujui klaim barang.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final claim = entry.claim;
              final found = entry.found;
              final msgs = entry.msgs;
              final isOwner = found.ownerId == userId;

              final String statusLabel;
              final Color statusBg;
              final Color statusFg;
              if (claim.status == ClaimStatus.rejected ||
                  claim.status == ClaimStatus.cancelled) {
                statusLabel = 'Dibatalkan (Bukti Audit)';
                statusBg = const Color(0xFFFEE2E2);
                statusFg = const Color(0xFFB91C1C);
              } else if (found.status == ReportStatus.resolved ||
                  (claim.ownerConfirmedResolution &&
                      claim.claimantConfirmedResolution)) {
                statusLabel = 'Selesai (Arsip)';
                statusBg = const Color(0xFFDCFCE7);
                statusFg = const Color(0xFF166534);
              } else {
                final userDone = isOwner
                    ? claim.ownerConfirmedResolution
                    : claim.claimantConfirmedResolution;
                statusLabel = userDone
                    ? 'Menunggu Konfirmasi'
                    : 'Perlu Serah Terima';
                statusBg = const Color(0xFFE0F2FE);
                statusFg = const Color(0xFF0369A1);
              }

              final lastPreview = msgs.isEmpty
                  ? 'Belum ada pesan — ketuk untuk mulai koordinasi.'
                  : msgs.last.message;

              return Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFE1F3E5),
                    child: Icon(
                      isOwner
                          ? Icons.volunteer_activism_outlined
                          : Icons.chat_outlined,
                      color: const Color(0xFF0A5934),
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          found.nameItem,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: statusFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${isOwner ? "Penemu" : "Pengklaim"} · ${msgs.length} pesan permanen',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          lastPreview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.chat,
                    arguments: (service: matching, claimId: claim.id),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
