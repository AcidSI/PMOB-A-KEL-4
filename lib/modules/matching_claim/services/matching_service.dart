import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';

class MatchingService {
  MatchingService({
    required this.items,
    this.onClaimPersisted,
    this.onAllClaimsReplaced,
    this.onCommentPersisted,
    this.onCommentsReplaced,
    this.onMatchStatePersisted,
    this.onItemStatusChanged,
    this.onNotificationCreated,
    this.onChatMessageCreated,
    this.onAbuseReportPersisted,
  });

  static const double notificationThreshold = 60;
  static const double highMatchThreshold = 80;
  static const int maxCandidatesPerReport = 5;
  static const int maxActiveClaims = 3;
  static const int maxClaimAttemptsPerItem = 3;
  static const Duration claimSuspension = Duration(days: 7);
  static const List<String> categories = [
    'Dompet & Kartu',
    'Tas & Ransel',
    'Elektronik',
    'Kunci & Kendaraan',
    'Dokumen & Perlengkapan Kuliah',
    'Pakaian & Aksesori',
    'Botol & Perlengkapan Makan',
    'Perlengkapan Ibadah',
    'Perlengkapan Olahraga',
    'Lainnya',
  ];

  final List<Item> items;
  final List<ItemMatch> matches = [];
  final List<Claim> claims = [];
  final List<ClaimComment> _comments = [];
  final List<UserAbuseReport> abuseReports = [];
  final List<ModuleNotification> notifications = [];
  final Map<String, DateTime> _suspendedUntil = {};
  final Map<String, MatchStatus> _persistedMatchStates = {};
  int _nextId = 0;

  final ValueNotifier<int> chatChanges = ValueNotifier<int>(0);

  List<ClaimComment> get comments => List.unmodifiable(_comments);

  void Function(Claim claim)? onClaimPersisted;
  void Function(List<Claim> claims)? onAllClaimsReplaced;
  void Function(ClaimComment comment)? onCommentPersisted;
  void Function(String claimId, List<ClaimComment> comments)? onCommentsReplaced;
  void Function(String matchId, MatchStatus status)? onMatchStatePersisted;
  void Function(Item item)? onItemStatusChanged;
  void Function(
    ModuleNotification notification, {
    String? matchId,
    String? claimId,
    String? itemId,
  })? onNotificationCreated;
  void Function({
    required Claim claim,
    required Item foundItem,
    required ClaimComment comment,
    required String recipientId,
  })? onChatMessageCreated;
  void Function(UserAbuseReport report)? onAbuseReportPersisted;

  void hydrateState({
    Iterable<Claim> savedClaims = const [],
    Iterable<ClaimComment> savedComments = const [],
    Iterable<UserAbuseReport> savedAbuseReports = const [],
    Map<String, MatchStatus> savedMatchStates = const {},
  }) {
    _persistedMatchStates
      ..clear()
      ..addAll(savedMatchStates);
    claims
      ..clear()
      ..addAll(savedClaims);
    _comments
      ..clear()
      ..addAll(savedComments);
    abuseReports
      ..clear()
      ..addAll(savedAbuseReports);

    var maxSeq = _nextId;
    for (final entry in [
      ...claims.map((c) => c.id),
      ..._comments.map((c) => c.id),
      ...abuseReports.map((r) => r.id),
    ]) {
      final tail = entry.split('-').last;
      final parsed = int.tryParse(tail);
      if (parsed != null && parsed > maxSeq) maxSeq = parsed;
    }
    _nextId = maxSeq;
    chatChanges.value++;
  }

  Future<void> syncFromServer() async {
    if (!ApiClient.instance.isConfigured) return;
    try {
      final remoteMatches = await ApiClient.instance.fetchMatches();
      matches
        ..clear()
        ..addAll(remoteMatches);

      final remoteClaims = await ApiClient.instance.fetchClaims();
      final pendingLocal = claims
          .where((c) => c.id.startsWith('claim-'))
          .toList();
      claims
        ..clear()
        ..addAll(remoteClaims);
      for (final local in pendingLocal) {
        final alreadySynced = remoteClaims.any(
          (rc) =>
              rc.foundItemId == local.foundItemId &&
              rc.claimantId == local.claimantId &&
              rc.status == local.status,
        );
        if (!alreadySynced) {
          claims.add(local);
        }
      }
      onAllClaimsReplaced?.call(List<Claim>.from(claims));

      for (final rc in remoteClaims) {
        if (rc.status == ClaimStatus.approved ||
            rc.status == ClaimStatus.rejected) {
          await syncCommentsFromServer(rc.id);
        }
      }
      chatChanges.value++;
    } catch (e) {
      debugPrint('MatchingService.syncFromServer skipped: $e');
    }
  }

  Future<void> syncCommentsFromServer(String claimId) async {
    if (!ApiClient.instance.isConfigured) return;
    try {
      final remoteComments = await ApiClient.instance.fetchComments(claimId);
      final optimistic = _comments
          .where(
            (c) =>
                c.claimId == claimId &&
                c.id.startsWith('comment-') &&
                !remoteComments.any(
                  (rc) =>
                      rc.senderId == c.senderId && rc.message == c.message,
                ),
          )
          .toList();
      _comments.removeWhere((c) => c.claimId == claimId);
      _comments.addAll(remoteComments);
      _comments.addAll(optimistic);
      onCommentsReplaced?.call(claimId, remoteComments);
      chatChanges.value++;
    } catch (e) {
      debugPrint('MatchingService.syncCommentsFromServer skipped: $e');
    }
  }

  List<ItemMatch> get visibleMatches =>
      matches.where((match) => match.status != MatchStatus.dismissed).toList()
        ..sort((a, b) => b.score.compareTo(a.score));

  List<Claim> claimsForOwner(String ownerId) =>
      claims
          .where((claim) => _foundItem(claim.foundItemId)?.ownerId == ownerId)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<Claim> claimsForUser(String userId) =>
      claims.where((claim) => claim.claimantId == userId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<ClaimComment> commentsFor(String claimId) =>
      _comments.where((comment) => comment.claimId == claimId).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<ModuleNotification> notificationsFor(String userId) =>
      notifications
          .where((notification) => notification.recipientId == userId)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Item? itemById(String id) {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  ItemMatch? matchById(String id) {
    for (final match in matches) {
      if (match.id == id) return match;
    }
    return null;
  }

  Claim? claimById(String id) {
    for (final claim in claims) {
      if (claim.id == id) return claim;
    }
    return null;
  }

  int rejectedClaimCount(String foundItemId, String userId) => claims
      .where(
        (claim) =>
            claim.foundItemId == foundItemId &&
            claim.claimantId == userId &&
            claim.status == ClaimStatus.rejected,
      )
      .length;

  int remainingClaimAttempts(String foundItemId, String userId) {
    final used = rejectedClaimCount(foundItemId, userId);
    final left = maxClaimAttemptsPerItem - used;
    return left < 0 ? 0 : left;
  }

  Claim? openClaimForUser(String foundItemId, String userId) {
    for (final claim in claims) {
      if (claim.foundItemId == foundItemId &&
          claim.claimantId == userId &&
          (claim.status == ClaimStatus.pending ||
              claim.status == ClaimStatus.approved)) {
        return claim;
      }
    }
    return null;
  }

  Claim? latestClaimForUser(String foundItemId, String userId) {
    final open = openClaimForUser(foundItemId, userId);
    if (open != null) return open;
    final userClaims = claims
        .where(
          (c) =>
              c.foundItemId == foundItemId &&
              c.claimantId == userId &&
              c.status != ClaimStatus.cancelled,
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return userClaims.isEmpty ? null : userClaims.first;
  }

  void addReport(Item item, {DateTime? now}) {
    if (items.any((existing) => existing.id == item.id)) {
      throw StateError('Laporan dengan ID yang sama sudah tersedia.');
    }
    items.insert(0, item);
    refreshMatches(now: now);
  }

  void refreshMatches({DateTime? now}) {
    final currentTime = now ?? DateTime.now();
    final previous = {for (final match in matches) match.id: match};
    final previousPairs = {
      for (final match in matches) (match.lostItemId, match.foundItemId),
    };
    final candidates = <ItemMatch>[];
    final acceptedMatches = <ItemMatch>[];
    final candidateCounts = <String, int>{};

    final lostItems = items.where(
      (item) => !item.isFound && item.status == ReportStatus.active,
    );
    final foundItems = items.where(
      (item) => item.isFound && item.status == ReportStatus.active,
    );

    for (final lost in lostItems) {
      for (final found in foundItems) {
        if (lost.id == found.id) continue;
        final multiplier = _categoryMultiplier(lost, found);
        final lostDate = lost.eventDate;
        final foundDate = found.eventDate;
        if (multiplier == null || lostDate == null || foundDate == null) {
          continue;
        }
        if (foundDate.isBefore(lostDate.subtract(const Duration(days: 1)))) {
          continue;
        }

        final text = _textSimilarity(lost, found);
        final location = _locationScore(lost, found);
        final time = _timeScore(lostDate, foundDate);
        final score =
            ((text * .4) + (location * .35) + (time * .25)) * multiplier;
        if (score < notificationThreshold) continue;

        final id = '${lost.id}::${found.id}';
        final old = previous[id];
        final persistedStatus = _persistedMatchStates[id];
        final match = ItemMatch(
          id: id,
          lostItemId: lost.id,
          foundItemId: found.id,
          textScore: text,
          locationScore: location,
          timeScore: time,
          categoryMultiplier: multiplier,
          score: score.clamp(0, 100).toDouble(),
          status: old?.status ?? persistedStatus ?? MatchStatus.suggested,
        );
        candidates.add(match);
      }
    }

    candidates.sort((a, b) => b.score.compareTo(a.score));
    for (final match in candidates) {
      final lostCount = candidateCounts[match.lostItemId] ?? 0;
      final foundCount = candidateCounts[match.foundItemId] ?? 0;
      if (lostCount >= maxCandidatesPerReport ||
          foundCount >= maxCandidatesPerReport) {
        continue;
      }
      candidateCounts[match.lostItemId] = lostCount + 1;
      candidateCounts[match.foundItemId] = foundCount + 1;

      if (!previousPairs.contains((match.lostItemId, match.foundItemId))) {
        _notifyMatchOwners(match, currentTime);
      }
      match.status = _statusForMatch(match, previous[match.id]);
      acceptedMatches.add(match);
    }
    for (final previousMatch in matches) {
      final hasOpenClaim = claims.any(
        (claim) =>
            claim.matchId == previousMatch.id &&
            (claim.status == ClaimStatus.pending ||
                claim.status == ClaimStatus.approved),
      );
      if (hasOpenClaim &&
          !acceptedMatches.any((match) => match.id == previousMatch.id)) {
        acceptedMatches.add(previousMatch);
      }
    }
    matches
      ..clear()
      ..addAll(acceptedMatches);
  }

  void markViewed(String matchId) {
    final match = matchById(matchId);
    if (match != null && match.status == MatchStatus.suggested) {
      match.status = MatchStatus.viewed;
      _persistedMatchStates[matchId] = MatchStatus.viewed;
      onMatchStatePersisted?.call(matchId, MatchStatus.viewed);
    }
  }

  void dismissMatch(String matchId, String userId) {
    final match = matchById(matchId);
    if (match == null) throw StateError('Kecocokan tidak ditemukan.');
    if (!_isParticipant(match, userId)) {
      throw StateError('Anda tidak berhak mengabaikan kecocokan ini.');
    }
    if (match.status == MatchStatus.claimed) {
      throw StateError('Kecocokan dengan klaim aktif tidak dapat diabaikan.');
    }
    match.status = MatchStatus.dismissed;
    _persistedMatchStates[matchId] = MatchStatus.dismissed;
    onMatchStatePersisted?.call(matchId, MatchStatus.dismissed);
  }

  Claim submitClaim({
    required String matchId,
    required String claimantId,
    required bool emailVerified,
    required String answers,
    required String reason,
    required String evidence,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final match = matchById(matchId);
    if (match == null || match.status == MatchStatus.dismissed) {
      throw StateError('Kecocokan tidak tersedia untuk diklaim.');
    }
    final found = _foundItem(match.foundItemId);
    if (found == null || found.status != ReportStatus.active) {
      throw StateError('Laporan barang temuan tidak lagi aktif.');
    }
    final lost = itemById(match.lostItemId);
    if (lost == null || lost.status != ReportStatus.active) {
      throw StateError('Laporan kehilangan tidak lagi aktif untuk diklaim.');
    }
    if (found.ownerId == claimantId) {
      throw StateError('Anda tidak dapat mengklaim laporan milik sendiri.');
    }
    if (!emailVerified) {
      throw StateError(
        'Klaim hanya tersedia untuk email kampus terverifikasi.',
      );
    }
    final suspension = _suspendedUntil[claimantId];
    if (suspension != null && currentTime.isBefore(suspension)) {
      throw StateError(
        'Hak klaim ditangguhkan hingga ${_dateLabel(suspension)}.',
      );
    }
    final activeClaims = claims.where(
      (claim) =>
          claim.claimantId == claimantId &&
          (claim.status == ClaimStatus.pending ||
              claim.status == ClaimStatus.approved &&
                  _foundItem(claim.foundItemId)?.status !=
                      ReportStatus.resolved),
    );
    if (activeClaims.length >= maxActiveClaims) {
      throw StateError('Maksimal 3 klaim aktif dapat dimiliki sekaligus.');
    }
    final hasOpenClaim = claims.any(
      (claim) =>
          claim.foundItemId == found.id &&
          claim.claimantId == claimantId &&
          (claim.status == ClaimStatus.pending ||
              claim.status == ClaimStatus.approved),
    );
    if (hasOpenClaim) {
      throw StateError('Anda masih memiliki klaim aktif untuk laporan ini.');
    }
    if (remainingClaimAttempts(found.id, claimantId) <= 0) {
      throw StateError(
        'Batas maksimal $maxClaimAttemptsPerItem kali pengajuan klaim untuk '
        'barang ini telah habis.',
      );
    }
    if (found.verificationDetails.isNotEmpty && answers.trim().isEmpty) {
      throw StateError('Jawaban detail pembeda wajib diisi.');
    }
    if (reason.trim().isEmpty) {
      throw StateError('Alasan atau bukti kepemilikan wajib diisi.');
    }

    final claim = Claim(
      id: _id('claim'),
      matchId: matchId,
      foundItemId: found.id,
      claimantId: claimantId,
      answers: answers.trim(),
      reason: reason.trim(),
      evidence: evidence.trim(),
      createdAt: currentTime,
    );
    claims.add(claim);
    match.status = MatchStatus.claimed;
    _persistedMatchStates[match.id] = MatchStatus.claimed;
    found.status = ReportStatus.inVerification;
    lost.status = ReportStatus.inVerification;
    onClaimPersisted?.call(claim);
    onMatchStatePersisted?.call(match.id, MatchStatus.claimed);
    onItemStatusChanged?.call(found);
    onItemStatusChanged?.call(lost);
    _addNotification(
      found.ownerId,
      'Klaim baru',
      'Ada klaim baru untuk ${found.nameItem}.',
      currentTime,
      matchId: match.id,
      claimId: claim.id,
      itemId: found.id,
    );
    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance
            .createClaim(
              matchId: matchId,
              foundReportId: found.id,
              lostReportId: match.lostItemId,
              answers: answers.trim(),
              reason: reason.trim(),
              evidence: evidence.trim(),
            )
            .then((remote) {
              final idx = claims.indexWhere((c) => c.id == claim.id);
              if (idx != -1) claims[idx] = remote;
              onClaimPersisted?.call(remote);
              chatChanges.value++;
            })
            .catchError((Object e) {
              debugPrint('MatchingService.submitClaim remote failed: $e');
            }),
      );
    }
    return claim;
  }

  ClaimComment addComment({
    required String claimId,
    required String senderId,
    required String message,
    DateTime? now,
  }) {
    final claim = claimById(claimId);
    if (claim == null) throw StateError('Klaim tidak ditemukan.');
    final found = _foundItem(claim.foundItemId);
    if (found == null ||
        (senderId != claim.claimantId && senderId != found.ownerId)) {
      throw StateError('Hanya pihak yang terlibat yang dapat mengirim pesan.');
    }
    if (claim.status != ClaimStatus.approved) {
      throw StateError(
        'Chat dalam aplikasi hanya terbuka setelah penemu menyetujui '
        'verifikasi klaim.',
      );
    }
    if (found.status == ReportStatus.resolved) {
      throw StateError(
        'Serah terima sudah selesai; riwayat percakapan diarsipkan permanen.',
      );
    }
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      throw StateError('Pesan tidak boleh kosong.');
    }
    if (trimmed.length > 2000) {
      throw StateError('Pesan maksimal 2000 karakter.');
    }
    final comment = ClaimComment(
      id: _id('comment'),
      claimId: claimId,
      senderId: senderId,
      message: trimmed,
      createdAt: now ?? DateTime.now(),
    );
    _comments.add(comment);
    chatChanges.value++;
    onCommentPersisted?.call(comment);

    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance
            .sendComment(claimId, comment.message)
            .then((remote) {
              final alreadyFetched = _comments.any((c) => c.id == remote.id);
              final idx = _comments.indexWhere((c) => c.id == comment.id);
              if (alreadyFetched) {
                if (idx != -1) _comments.removeAt(idx);
              } else if (idx != -1) {
                _comments[idx] = remote;
              } else {
                _comments.add(remote);
              }
              onCommentPersisted?.call(remote);
              chatChanges.value++;
            })
            .catchError((Object e) {
              debugPrint('MatchingService.addComment remote failed: $e');
            }),
      );
    }

    final recipientId =
        senderId == claim.claimantId ? found.ownerId : claim.claimantId;
    if (recipientId != null && recipientId.isNotEmpty) {
      final notice = ModuleNotification(
        id: _id('notification'),
        recipientId: recipientId,
        title: 'Pesan chat: ${found.nameItem}',
        message: comment.message,
        createdAt: comment.createdAt,
        matchId: claim.matchId,
        claimId: claim.id,
        itemId: found.id,
      );
      notifications.add(notice);
      if (onChatMessageCreated != null) {
        onChatMessageCreated!(
          claim: claim,
          foundItem: found,
          comment: comment,
          recipientId: recipientId,
        );
      } else {
        onNotificationCreated?.call(
          notice,
          matchId: claim.matchId,
          claimId: claim.id,
          itemId: found.id,
        );
      }
    }
    return comment;
  }

  UserAbuseReport reportAbuse({
    required String claimId,
    required String reporterId,
    required AbuseReportReason reason,
    String note = '',
    DateTime? now,
  }) {
    final claim = claimById(claimId);
    if (claim == null) throw StateError('Klaim tidak ditemukan.');
    final found = _foundItem(claim.foundItemId);
    final ownerId = found?.ownerId;
    if (found == null ||
        ownerId == null ||
        (reporterId != claim.claimantId && reporterId != ownerId)) {
      throw StateError(
        'Hanya pihak yang terlibat dalam klaim yang dapat melapor.',
      );
    }
    final reportedUserId =
        reporterId == claim.claimantId ? ownerId : claim.claimantId;
    final alreadyReported = abuseReports.any(
      (entry) =>
          entry.claimId == claimId &&
          entry.reporterId == reporterId &&
          entry.reason == reason,
    );
    if (alreadyReported) {
      throw StateError(
        'Laporan dengan kategori ini sudah tercatat untuk ditinjau petugas.',
      );
    }
    final report = UserAbuseReport(
      id: _id('abuse'),
      claimId: claimId,
      reportId: found.id,
      reporterId: reporterId,
      reportedUserId: reportedUserId,
      reason: reason,
      note: note.trim(),
      createdAt: now ?? DateTime.now(),
    );
    abuseReports.insert(0, report);
    onAbuseReportPersisted?.call(report);
    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance
            .reportAbuse(claimId, reason: reason, note: note.trim())
            .catchError((Object e) {
              debugPrint('MatchingService.reportAbuse remote failed: $e');
            }),
      );
    }
    return report;
  }

  List<UserAbuseReport> abuseReportsForClaim(String claimId) =>
      abuseReports.where((r) => r.claimId == claimId).toList();

  void decideClaim({
    required String claimId,
    required String ownerId,
    required bool approve,
    DateTime? now,
  }) {
    final claim = claimById(claimId);
    if (claim == null) throw StateError('Klaim tidak ditemukan.');
    final found = _foundItem(claim.foundItemId);
    if (found?.ownerId != ownerId) {
      throw StateError('Hanya pemilik laporan temuan yang dapat memutuskan.');
    }
    if (claim.status != ClaimStatus.pending) {
      throw StateError('Klaim ini sudah diputuskan.');
    }
    if (approve &&
        claims.any(
          (other) =>
              other.id != claim.id &&
              other.foundItemId == claim.foundItemId &&
              other.status == ClaimStatus.approved,
        )) {
      throw StateError('Laporan ini sudah memiliki klaim yang disetujui.');
    }
    final currentTime = now ?? DateTime.now();
    claim.status = approve ? ClaimStatus.approved : ClaimStatus.rejected;
    claim.decidedAt = currentTime;
    if (!approve) {
      final match = matchById(claim.matchId);
      if (match != null) {
        match.status = MatchStatus.viewed;
        _persistedMatchStates[match.id] = MatchStatus.viewed;
        onMatchStatePersisted?.call(match.id, MatchStatus.viewed);
      }
      final recentRejectedItems = claims
          .where(
            (entry) =>
                entry.claimantId == claim.claimantId &&
                entry.status == ClaimStatus.rejected &&
                entry.decidedAt != null &&
                !entry.decidedAt!.isBefore(
                  currentTime.subtract(const Duration(days: 7)),
                ),
          )
          .map((e) => e.foundItemId)
          .toSet();
      if (recentRejectedItems.length >= 3) {
        _suspendedUntil[claim.claimantId] = currentTime.add(claimSuspension);
      }
      _restoreFoundStatusIfNoOpenClaims(found!);
      onClaimPersisted?.call(claim);
      final remaining = remainingClaimAttempts(found.id, claim.claimantId);
      _addNotification(
        claim.claimantId,
        'Klaim ditolak',
        remaining > 0
            ? 'Klaim ${found.nameItem} belum disetujui. Tersisa $remaining '
                  'kesempatan mengajukan ulang dengan ciri lebih spesifik.'
            : 'Klaim ${found.nameItem} ditolak dan kesempatan pengajuan '
                  'untuk barang ini telah habis.',
        currentTime,
        matchId: claim.matchId,
        claimId: claim.id,
        itemId: found.id,
      );
    } else {
      onClaimPersisted?.call(claim);
      _addNotification(
        claim.claimantId,
        'Klaim disetujui',
        'Pemilik menyetujui klaim ${found!.nameItem}.',
        currentTime,
        matchId: claim.matchId,
        claimId: claim.id,
        itemId: found.id,
      );
    }
    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance.decideClaim(claimId, approve: approve).catchError((
          Object e,
        ) {
          debugPrint('MatchingService.decideClaim remote failed: $e');
        }),
      );
    }
  }

  void cancelClaim({
    required String claimId,
    required String claimantId,
    DateTime? now,
  }) {
    final claim = claimById(claimId);
    if (claim == null || claim.claimantId != claimantId) {
      throw StateError('Hanya pengklaim yang dapat membatalkan klaim ini.');
    }
    if (claim.status != ClaimStatus.pending) {
      throw StateError('Hanya klaim yang menunggu yang dapat dibatalkan.');
    }
    claim.status = ClaimStatus.cancelled;
    claim.decidedAt = now ?? DateTime.now();
    final found = _foundItem(claim.foundItemId);
    if (found != null) _restoreFoundStatusIfNoOpenClaims(found);
    final match = matchById(claim.matchId);
    if (match != null) {
      match.status = MatchStatus.viewed;
      _persistedMatchStates[match.id] = MatchStatus.viewed;
      onMatchStatePersisted?.call(match.id, MatchStatus.viewed);
    }
    onClaimPersisted?.call(claim);
  }

  Future<void> confirmResolution({
    required String claimId,
    required String userId,
    DateTime? now,
  }) async {
    final claim = claimById(claimId);
    if (claim == null || claim.status != ClaimStatus.approved) {
      throw StateError(
        'Klaim harus disetujui sebelum barang dinyatakan selesai.',
      );
    }
    final found = _foundItem(claim.foundItemId);
    final lost = itemById(matchById(claim.matchId)?.lostItemId ?? '');
    if (found == null || lost == null) {
      throw StateError('Laporan pasangan klaim tidak ditemukan.');
    }
    final isClaimant = userId == claim.claimantId;
    final isOwner = userId == found.ownerId;
    if (!isClaimant && !isOwner) {
      throw StateError(
        'Hanya kedua pihak yang dapat mengonfirmasi serah terima.',
      );
    }

    final wasResolved =
        claim.claimantConfirmedResolution && claim.ownerConfirmedResolution;
    if (ApiClient.instance.isConfigured) {
      final remoteClaim = await ApiClient.instance.confirmResolution(claimId);
      claim.claimantConfirmedResolution =
          remoteClaim.claimantConfirmedResolution;
      claim.ownerConfirmedResolution = remoteClaim.ownerConfirmedResolution;
    } else {
      if (isClaimant) {
        claim.claimantConfirmedResolution = true;
      } else {
        claim.ownerConfirmedResolution = true;
      }
    }
    if (claim.claimantConfirmedResolution && claim.ownerConfirmedResolution) {
      found.status = ReportStatus.resolved;
      lost.status = ReportStatus.resolved;
      onItemStatusChanged?.call(found);
      onItemStatusChanged?.call(lost);
      if (!wasResolved) {
        _addNotification(
          claim.claimantId,
          'Laporan selesai',
          '${found.nameItem} telah dikonfirmasi diterima oleh kedua pihak.',
          now ?? DateTime.now(),
          matchId: claim.matchId,
          claimId: claim.id,
          itemId: found.id,
        );
        _addNotification(
          found.ownerId,
          'Laporan selesai',
          '${found.nameItem} telah dikonfirmasi diterima oleh kedua pihak.',
          now ?? DateTime.now(),
          matchId: claim.matchId,
          claimId: claim.id,
          itemId: found.id,
        );
      }
    }
    onClaimPersisted?.call(claim);
  }

  UserAbuseReport revokeApprovedClaim({
    required String claimId,
    required String ownerId,
    required String reason,
    DateTime? now,
  }) {
    final claim = claimById(claimId);
    if (claim == null) throw StateError('Klaim tidak ditemukan.');
    final found = _foundItem(claim.foundItemId);
    if (found == null || found.ownerId != ownerId) {
      throw StateError(
        'Hanya penemu barang yang dapat membatalkan persetujuan klaim.',
      );
    }
    if (claim.status != ClaimStatus.approved) {
      throw StateError('Hanya klaim yang disetujui yang dapat dibatalkan.');
    }
    if (found.status == ReportStatus.resolved) {
      throw StateError('Laporan sudah selesai diserahkan dan tidak dapat dibuka ulang.');
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw StateError('Alasan pembatalan persetujuan wajib diisi.');
    }

    final currentTime = now ?? DateTime.now();
    claim.status = ClaimStatus.rejected;
    claim.decidedAt = currentTime;
    onClaimPersisted?.call(claim);

    final match = matchById(claim.matchId);
    if (match != null) {
      match.status = MatchStatus.viewed;
      _persistedMatchStates[match.id] = MatchStatus.viewed;
      onMatchStatePersisted?.call(match.id, MatchStatus.viewed);
    }

    final recentRejections = claims.where(
      (entry) =>
          entry.claimantId == claim.claimantId &&
          entry.status == ClaimStatus.rejected &&
          entry.decidedAt != null &&
          !entry.decidedAt!.isBefore(
            currentTime.subtract(const Duration(days: 7)),
          ),
    );
    if (recentRejections.length >= 3) {
      _suspendedUntil[claim.claimantId] = currentTime.add(claimSuspension);
    }

    _restoreFoundStatusIfNoOpenClaims(found);

    final abuseReport = UserAbuseReport(
      id: _id('abuse'),
      claimId: claimId,
      reportId: found.id,
      reporterId: ownerId,
      reportedUserId: claim.claimantId,
      reason: AbuseReportReason.fakeClaim,
      note: 'Persetujuan dibatalkan penemu: $cleanReason',
      createdAt: currentTime,
    );
    abuseReports.insert(0, abuseReport);
    onAbuseReportPersisted?.call(abuseReport);
    if (ApiClient.instance.isConfigured) {
      unawaited(
        ApiClient.instance
            .revokeClaim(claimId, reason: cleanReason)
            .catchError((Object e) {
              debugPrint('MatchingService.revokeApprovedClaim remote failed: $e');
            }),
      );
    }

    _addNotification(
      claim.claimantId,
      'Persetujuan klaim dibatalkan',
      'Penemu membatalkan persetujuan klaim ${found.nameItem}: $cleanReason',
      currentTime,
      matchId: claim.matchId,
      claimId: claim.id,
      itemId: found.id,
    );

    return abuseReport;
  }

  void markNotificationRead(String notificationId) {
    for (final notification in notifications) {
      if (notification.id == notificationId) notification.isRead = true;
    }
  }

  Item? _foundItem(String id) {
    final item = itemById(id);
    return item?.isFound == true ? item : null;
  }

  bool _isParticipant(ItemMatch match, String userId) =>
      itemById(match.lostItemId)?.ownerId == userId ||
      itemById(match.foundItemId)?.ownerId == userId;

  double? _categoryMultiplier(Item lost, Item found) {
    final lostCategories = _categoriesFor(lost);
    final foundCategories = _categoriesFor(found);
    if (lostCategories.contains('Lainnya') ||
        foundCategories.contains('Lainnya')) {
      return .7;
    }
    if (lostCategories.any(foundCategories.contains)) return 1;

    const related = {
      'Dompet & Kartu|Tas & Ransel',
      'Dompet & Kartu|Dokumen & Perlengkapan Kuliah',
      'Elektronik|Tas & Ransel',
      'Elektronik|Dokumen & Perlengkapan Kuliah',
      'Kunci & Kendaraan|Pakaian & Aksesori',
      'Botol & Perlengkapan Makan|Tas & Ransel',
      'Perlengkapan Ibadah|Tas & Ransel',
      'Perlengkapan Olahraga|Pakaian & Aksesori',
    };
    for (final left in lostCategories) {
      for (final right in foundCategories) {
        final pair = [left, right]..sort();
        if (related.contains('${pair[0]}|${pair[1]}')) return .8;
      }
    }
    return null;
  }

  Set<String> _categoriesFor(Item item) => {
    item.category,
    if (item.category2 != null && item.category2!.trim().isNotEmpty)
      item.category2!,
  };

  double _textSimilarity(Item lost, Item found) {
    final name = _stringSimilarity(lost.nameItem, found.nameItem);
    final description = _stringSimilarity(lost.description, found.description);
    var score = (name * .65) + (description * .35);
    if (_sameOptional(lost.color, found.color)) score += 5;
    if (_sameOptional(lost.brand, found.brand)) score += 5;
    return score.clamp(0, 100).toDouble();
  }

  double _locationScore(Item lost, Item found) {
    double? score;
    if (lost.latitude != null &&
        lost.longitude != null &&
        found.latitude != null &&
        found.longitude != null) {
      final distance = _distanceInMeters(
        lost.latitude!,
        lost.longitude!,
        found.latitude!,
        found.longitude!,
      );
      score = distance <= 200
          ? 100
          : distance >= 1000
          ? 0
          : (1000 - distance) * 100 / 800;
    }
    if (_normalize(lost.location) == _normalize(found.location)) {
      score = (score ?? 0).clamp(70, 100).toDouble();
    }
    return score ?? 0;
  }

  double _timeScore(DateTime lost, DateTime found) {
    final hours = lost.difference(found).inHours.abs().toDouble();
    if (hours <= 24) return 100;
    if (hours >= 168) return 0;
    return (168 - hours) * 100 / 144;
  }

  double _stringSimilarity(String left, String right) {
    final a = _normalize(left);
    final b = _normalize(right);
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 100;
    final aGrams = _trigrams(a);
    final bGrams = _trigrams(b);
    final overlap = aGrams.intersection(bGrams).length;
    if (overlap == 0) return 0;
    return 200 * overlap / (aGrams.length + bGrams.length);
  }

  Set<String> _trigrams(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ');
    if (compact.length < 3) return {compact};
    return {
      for (var index = 0; index <= compact.length - 3; index++)
        compact.substring(index, index + 3),
    };
  }

  double _distanceInMeters(
    double latitude1,
    double longitude1,
    double latitude2,
    double longitude2,
  ) {
    const earthRadius = 6371000.0;
    final lat1 = _radians(latitude1);
    final lat2 = _radians(latitude2);
    final deltaLat = _radians(latitude2 - latitude1);
    final deltaLng = _radians(longitude2 - longitude1);
    final haversine =
        math.pow(math.sin(deltaLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(deltaLng / 2), 2);
    return earthRadius * 2 * math.asin(math.sqrt(haversine.clamp(0, 1)));
  }

  double _radians(double value) => value * 3.141592653589793 / 180;

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  bool _sameOptional(String? left, String? right) =>
      left != null &&
      right != null &&
      left.trim().isNotEmpty &&
      _normalize(left) == _normalize(right);

  MatchStatus _statusForMatch(ItemMatch match, ItemMatch? old) {
    if (old?.status == MatchStatus.dismissed ||
        old?.status == MatchStatus.claimed) {
      return old!.status;
    }
    return old?.status ?? MatchStatus.suggested;
  }

  void _notifyMatchOwners(ItemMatch match, DateTime createdAt) {
    final lost = itemById(match.lostItemId);
    final found = itemById(match.foundItemId);
    final ownerIds = {
      lost?.ownerId,
      found?.ownerId,
    }.whereType<String>().where((ownerId) => ownerId.isNotEmpty);
    for (final ownerId in ownerIds) {
      _addNotification(
        ownerId,
        'Potensi kecocokan ${match.score.toStringAsFixed(0)}%',
        'Ada laporan pasangan baru yang mungkin cocok.',
        createdAt,
        matchId: match.id,
        itemId: found?.id,
      );
    }
  }

  void _addNotification(
    String? recipientId,
    String title,
    String message,
    DateTime createdAt, {
    String? matchId,
    String? claimId,
    String? itemId,
  }) {
    if (recipientId == null || recipientId.isEmpty) return;
    final notice = ModuleNotification(
      id: _id('notification'),
      recipientId: recipientId,
      title: title,
      message: message,
      createdAt: createdAt,
      matchId: matchId,
      claimId: claimId,
      itemId: itemId,
    );
    notifications.add(notice);
    onNotificationCreated?.call(
      notice,
      matchId: matchId,
      claimId: claimId,
      itemId: itemId,
    );
  }

  void _restoreFoundStatusIfNoOpenClaims(Item found) {
    final hasOpenClaim = claims.any(
      (claim) =>
          claim.foundItemId == found.id &&
          (claim.status == ClaimStatus.pending ||
              claim.status == ClaimStatus.approved),
    );
    if (!hasOpenClaim && found.status == ReportStatus.inVerification) {
      found.status = ReportStatus.active;
      onItemStatusChanged?.call(found);
    }
    if (!hasOpenClaim) {
      for (final match in matches.where(
        (entry) => entry.foundItemId == found.id,
      )) {
        final lost = itemById(match.lostItemId);
        final hasOtherOpenClaim = claims.any((claim) {
          if (claim.status != ClaimStatus.pending &&
              claim.status != ClaimStatus.approved) {
            return false;
          }
          return matchById(claim.matchId)?.lostItemId == lost?.id;
        });
        if (lost?.status == ReportStatus.inVerification && !hasOtherOpenClaim) {
          lost!.status = ReportStatus.active;
          onItemStatusChanged?.call(lost);
        }
      }
    }
  }

  String _id(String prefix) => '$prefix-${++_nextId}';

  String _dateLabel(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/'
      '${value.year}';
}
