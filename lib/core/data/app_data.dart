import 'dart:async';

import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/core/data/local_database.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/core/services/secure_session_storage.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/matching_claim/services/report_notification_service.dart';
import 'package:find_it/modules/reporting/data/report_draft_store.dart';
import 'package:find_it/services/local_notification_service.dart';

class AppData {
  AppData._();

  static final AuthRepository auth = AuthRepository.seeded();

  static final ItemRepository repository = ItemRepository();
  static final MatchingService matchingService = MatchingService(
    items: repository.items,
  );

  static final ReportNotificationService reportNotifications =
      ReportNotificationService();
  static final ReportDraftStore reportDrafts = ReportDraftStore(
    onSave: (draft) => unawaited(LocalDatabase.instance.saveDraft(draft)),
    onClear: (isFound) =>
        unawaited(LocalDatabase.instance.deleteDraft(isFound: isFound)),
  );

  static bool _initialized = false;

  static Future<void> init({
    LocalNotificationService? localNotifications,
  }) async {
    if (_initialized) return;
    _initialized = true;

    final db = LocalDatabase.instance;
    await db.init();
    await ApiClient.instance.init();

    if (db.isReady) {
      final savedUsers = await db.loadUsers();
      auth.hydrateAccounts(savedUsers);

      final savedReports = await db.loadReports();
      repository.hydrateItems(savedReports);

      final savedDrafts = await db.loadDrafts();
      reportDrafts.hydrate(savedDrafts);

      final savedClaims = await db.loadClaims();
      final savedComments = await db.loadComments();
      final savedAbuseReports = await db.loadAbuseReports();
      final savedMatchStates = await db.loadMatchStates();
      matchingService.hydrateState(
        savedClaims: savedClaims,
        savedComments: savedComments,
        savedAbuseReports: savedAbuseReports,
        savedMatchStates: savedMatchStates,
      );
    }

    final savedEmail = await SecureSessionStorage.instance.readSessionEmail();
    if (savedEmail != null && savedEmail.isNotEmpty) {
      var account = auth.accountByEmail(savedEmail);
      if (account != null) {
        final serverUserId =
            await SecureSessionStorage.instance.readServerUserId();
        if (serverUserId != null && serverUserId.isNotEmpty) {
          account = account.copyWith(serverId: serverUserId);
        }
        final accessToken =
            await SecureSessionStorage.instance.readAccessToken();
        final refreshToken =
            await SecureSessionStorage.instance.readRefreshToken();
        final sessionId =
            await SecureSessionStorage.instance.readSessionId();
        AppSession.start(
          account,
          accessToken: accessToken,
          refreshToken: refreshToken,
          sessionId: sessionId,
          persist: false,
        );
      }
    }

    auth.onAccountPersisted = (account, password) {
      unawaited(db.saveUser(account, password));
    };

    repository.onItemPersisted = (item) {
      unawaited(db.saveReport(item));
    };
    repository.onAllItemsReplaced = (items) {
      unawaited(db.replaceAllReports(items));
    };

    matchingService.onClaimPersisted = (claim) {
      unawaited(db.saveClaim(claim));
    };
    matchingService.onAllClaimsReplaced = (claims) {
      unawaited(db.replaceAllClaims(claims));
    };
    matchingService.onCommentPersisted = (comment) {
      unawaited(db.saveComment(comment));
    };
    matchingService.onCommentsReplaced = (claimId, comments) {
      unawaited(db.replaceCommentsForClaim(claimId, comments));
    };
    matchingService.onMatchStatePersisted = (matchId, status) {
      unawaited(db.saveMatchState(matchId, status));
    };
    matchingService.onItemStatusChanged = (item) {
      unawaited(db.saveReport(item));
    };
    matchingService.onAbuseReportPersisted = (report) {
      unawaited(db.saveAbuseReport(report));
    };

    matchingService.refreshMatches();

    if (localNotifications != null) {
      reportNotifications.gateway = localNotifications;
      repository.onReportLifecycle = (item, action) {
        unawaited(localNotifications.notifyReportLifecycle(item, action));
      };
      matchingService.onNotificationCreated =
          (notice, {matchId, claimId, itemId}) {
            unawaited(
              localNotifications.notifyMatchingEvent(
                notice,
                matchId: matchId,
                claimId: claimId,
                itemId: itemId,
              ),
            );
          };
      matchingService.onChatMessageCreated = ({
        required claim,
        required foundItem,
        required comment,
        required recipientId,
      }) {
        final senderLabel = comment.senderId == foundItem.ownerId
            ? 'Penemu Barang'
            : 'Pengklaim Barang';
        unawaited(
          localNotifications.showVerifiedChatNotification(
            claimId: claim.id,
            itemName: foundItem.nameItem,
            senderLabel: senderLabel,
            messageText: comment.message,
            recipientId: recipientId,
          ),
        );
      };
    }
  }
}
