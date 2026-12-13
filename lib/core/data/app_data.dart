import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/modules/auth_profile/data/auth_repository.dart';
import 'package:find_it/modules/reporting/data/report_draft_store.dart';
import 'package:find_it/modules/matching_claim/services/matching_service.dart';
import 'package:find_it/modules/matching_claim/services/report_notification_service.dart';

class AppData {
  AppData._();

  // Modul Auth & Profil
  static final AuthRepository auth = AuthRepository.seeded();

  static final ItemRepository repository = ItemRepository();
  static final MatchingService matchingService = MatchingService(
    items: repository.items,
  );

  // Modul 1
  static final ReportNotificationService reportNotifications =
      ReportNotificationService();
  static final ReportDraftStore reportDrafts = ReportDraftStore();
}
