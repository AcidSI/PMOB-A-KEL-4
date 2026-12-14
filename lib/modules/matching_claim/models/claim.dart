enum ClaimStatus { pending, approved, rejected, cancelled }

class Claim {
  final String id;
  final String matchId;
  final String foundItemId;
  final String claimantId;
  final String answers;
  final String reason;
  final String evidence;
  final DateTime createdAt;
  ClaimStatus status;
  bool claimantConfirmedResolution;
  bool ownerConfirmedResolution;
  DateTime? decidedAt;

  Claim({
    required this.id,
    required this.matchId,
    required this.foundItemId,
    required this.claimantId,
    required this.answers,
    required this.reason,
    required this.evidence,
    required this.createdAt,
    this.status = ClaimStatus.pending,
    this.claimantConfirmedResolution = false,
    this.ownerConfirmedResolution = false,
    this.decidedAt,
  });
}

class ClaimComment {
  final String id;
  final String claimId;
  final String senderId;
  final String message;
  final DateTime createdAt;

  const ClaimComment({
    required this.id,
    required this.claimId,
    required this.senderId,
    required this.message,
    required this.createdAt,
  });
}

enum AbuseReportReason {
  extortion('Indikasi pemerasan / meminta uang tebusan'),
  intimidation('Intimidasi, ancaman, atau pelecehan'),
  fakeClaim('Klaim atau bukti kepemilikan palsu'),
  other('Pelanggaran aturan kampus lainnya');

  const AbuseReportReason(this.label);
  final String label;
}

class UserAbuseReport {
  final String id;
  final String claimId;
  final String reportId;
  final String reporterId;
  final String reportedUserId;
  final AbuseReportReason reason;
  final String note;
  final DateTime createdAt;

  const UserAbuseReport({
    required this.id,
    required this.claimId,
    required this.reportId,
    required this.reporterId,
    required this.reportedUserId,
    required this.reason,
    required this.note,
    required this.createdAt,
  });
}

class ModuleNotification {
  final String id;
  final String recipientId;
  final String title;
  final String message;
  final DateTime createdAt;
  final String? matchId;
  final String? claimId;
  final String? itemId;
  bool isRead;

  ModuleNotification({
    required this.id,
    required this.recipientId,
    required this.title,
    required this.message,
    required this.createdAt,
    this.matchId,
    this.claimId,
    this.itemId,
    this.isRead = false,
  });
}
