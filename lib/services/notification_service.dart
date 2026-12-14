import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/local_database.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/main.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/services/local_notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Pesan background diterima: ${message.messageId}');
  debugPrint('Data: ${message.data}');

  if (message.data['type'] == 'chat' && message.data['claimId'] != null) {
    final claimId = message.data['claimId'] as String;
    var isVerified = message.data['verified'] == 'true';
    if (!isVerified) {
      WidgetsFlutterBinding.ensureInitialized();
      await LocalDatabase.instance.init();
      final claims = await LocalDatabase.instance.loadClaims();
      isVerified = claims.any(
        (c) => c.id == claimId && c.status == ClaimStatus.approved,
      );
    }
    if (!isVerified) return;

    final itemName =
        message.data['itemName'] as String? ?? 'Barang Terverifikasi';
    final senderLabel =
        message.data['senderLabel'] as String? ?? 'Penemu Barang';
    final text =
        message.data['message'] as String? ??
        message.notification?.body ??
        'Pesan chat baru diterima.';

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveBackgroundNotificationResponse:
          localNotificationBackgroundHandler,
    );
    await plugin.show(
      id: LocalNotificationService.notificationIdForClaim(claimId),
      title: '$senderLabel · $itemName',
      body: text,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'findit_chat_channel',
          'Chat Serah Terima (Terverifikasi)',
          channelDescription:
              'Pesan chat serah terima barang setelah klaim diverifikasi penemu.',
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          color: Color(0xFF0A5934),
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction(
              'reply_chat',
              'Balas',
              inputs: <AndroidNotificationActionInput>[
                AndroidNotificationActionInput(
                  label: 'Tulis balasan chat serah terima...',
                ),
              ],
              showsUserInterface: false,
              cancelNotification: false,
            ),
            AndroidNotificationAction(
              'open_chat',
              'Buka Chat',
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: jsonEncode({
        'route': AppRoutes.chat,
        'claimId': claimId,
        'itemName': itemName,
      }),
    );
  }
}

class NotificationService {
  NotificationService(this.navigatorKey);

  final GlobalKey<NavigatorState> navigatorKey;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  final ValueNotifier<AuthorizationStatus?> authorizationStatus =
      ValueNotifier<AuthorizationStatus?>(null);

  StreamSubscription<String>? _registrationSubscription;
  RemoteMessage? _pendingInitialMessage;

  bool get hasPendingInitialMessage => _pendingInitialMessage != null;

  Future<void> init() async {
    await _requestPermission();
    _listenRegistration();
    await _messaging.register();
    _listenMessages();
    await _handleInitialMessage();
  }

  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission();
    authorizationStatus.value = settings.authorizationStatus;
    debugPrint('Status izin: ${settings.authorizationStatus}');
  }

  void _listenRegistration() {
    _registrationSubscription = _messaging.onRegistered.listen(
      (String id) {
        installationId.value = id;
        debugPrint('Firebase Installation ID: $id');
        unawaited(ApiClient.instance.syncFcmToken(id));
      },
      onError: (Object error) {
        debugPrint('Gagal registrasi ke FCM: $error');
      },
    );
  }

  void _listenMessages() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Pesan foreground: ${message.messageId}');
      debugPrint('Data pesan: ${message.data}');
      unawaited(AppData.matchingService.syncFromServer());
      if (message.data['type'] == 'chat' && message.data['claimId'] != null) {
        final claimId = message.data['claimId'] as String;
        final claim = AppData.matchingService.claimById(claimId);
        final isVerified =
            claim?.status == ClaimStatus.approved ||
            message.data['verified'] == 'true';
        if (isVerified) {
          unawaited(
            localNotificationService.showVerifiedChatNotification(
              claimId: claimId,
              itemName:
                  message.data['itemName'] as String? ??
                  message.notification?.title ??
                  'Chat Serah Terima',
              senderLabel:
                  message.data['senderLabel'] as String? ?? 'Penemu Barang',
              messageText:
                  message.data['message'] as String? ??
                  message.notification?.body ??
                  'Pesan baru diterima.',
              bypassLocalClaimCheck: message.data['verified'] == 'true',
            ),
          );
          return;
        }
      }
      final title = message.notification?.title;
      final body = message.notification?.body;
      if (title != null && title.isNotEmpty) {
        unawaited(
          localNotificationService.showRemotePushNotification(
            title: title,
            body: body ?? '',
            data: message.data,
          ),
        );
      }
      _showInAppBanner(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);
  }

  Future<void> _handleInitialMessage() async {
    final RemoteMessage? initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      if (navigatorKey.currentState != null) {
        _handleMessageTap(initialMessage);
      } else {
        _pendingInitialMessage = initialMessage;
      }
    }
  }

  void consumePendingInitialMessage() {
    final message = _pendingInitialMessage;
    if (message == null) return;
    _pendingInitialMessage = null;
    _handleMessageTap(message);
  }

  void _showInAppBanner(RemoteMessage message) {
    final overlayContext = navigatorKey.currentState?.overlay?.context;
    if (overlayContext == null) return;

    final title = message.notification?.title ?? 'Notifikasi baru';
    final hasNavigationData =
        message.data['itemId'] != null ||
        message.data['claimId'] != null ||
        message.data['matchId'] != null ||
        message.data['type'] == 'matching' ||
        message.data['type'] == 'match_detail' ||
        message.data['type'] == 'claim_detail';

    ScaffoldMessenger.of(overlayContext).showSnackBar(
      SnackBar(
        content: Text(title),
        duration: const Duration(seconds: 6),
        action: !hasNavigationData
            ? null
            : SnackBarAction(
                label: 'Lihat',
                onPressed: () => _handleMessageTap(message),
              ),
      ),
    );
  }

  void _handleMessageTap(RemoteMessage message) {
    final String? type = message.data['type']?.toString();
    final String? itemId = message.data['itemId']?.toString();
    final String? claimId = message.data['claimId']?.toString();
    final String? matchId = message.data['matchId']?.toString();

    if (type == 'chat' && claimId != null && claimId.isNotEmpty) {
      final claim = AppData.matchingService.claimById(claimId);
      if (claim == null || claim.status == ClaimStatus.approved) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.chat,
          arguments: claimId,
        );
        return;
      }
    }

    if (claimId != null && claimId.isNotEmpty) {
      navigatorKey.currentState?.pushNamed(
        AppRoutes.claimDetail,
        arguments: claimId,
      );
      return;
    }

    if ((type == 'match_detail' || type == 'matching') &&
        matchId != null &&
        matchId.isNotEmpty) {
      navigatorKey.currentState?.pushNamed(
        AppRoutes.matchDetail,
        arguments: matchId,
      );
      return;
    }

    if (itemId != null && itemId.isNotEmpty) {
      navigatorKey.currentState?.pushNamed(
        AppRoutes.detail,
        arguments: itemId,
      );
      return;
    }

    if (type == 'matching') {
      navigatorKey.currentState?.pushNamed(
        AppRoutes.matches,
        arguments: AppData.matchingService,
      );
      return;
    }

    debugPrint('Notifikasi tanpa data navigasi: ${message.data}');
  }

  void dispose() {
    _registrationSubscription?.cancel();
    installationId.dispose();
    authorizationStatus.dispose();
  }
}
