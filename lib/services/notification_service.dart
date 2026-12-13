import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/local_database.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/main.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/services/local_notification_service.dart';

/// Handler untuk pesan yang tiba saat aplikasi berada di background
/// atau sudah ditutup.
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

/// Mengatur izin, registrasi perangkat, dan penanganan notifikasi FCM.
class NotificationService {
  NotificationService(this.navigatorKey);

  /// Dipakai untuk berpindah layar dari luar widget, karena notifikasi
  /// dapat ditekan ketika tidak ada BuildContext yang aktif.
  final GlobalKey<NavigatorState> navigatorKey;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// Firebase Installation ID perangkat ini. Nilainya dipakai untuk
  /// mengirim notifikasi uji dari Firebase console.
  final ValueNotifier<String?> installationId = ValueNotifier<String?>(null);

  /// Status izin notifikasi yang diberikan pengguna.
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

  /// Meminta izin menampilkan notifikasi.
  /// Pada Android 13 ke atas, dialog izin sistem akan muncul.
  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission();
    authorizationStatus.value = settings.authorizationStatus;
    debugPrint('Status izin: ${settings.authorizationStatus}');
  }

  /// Berlangganan stream onRegistered SEBELUM memanggil register(),
  /// agar FID yang dikirim tidak terlewat.
  void _listenRegistration() {
    _registrationSubscription = _messaging.onRegistered.listen(
      (String id) {
        installationId.value = id;
        debugPrint('Firebase Installation ID: $id');
      },
      onError: (Object error) {
        debugPrint('Gagal registrasi ke FCM: $error');
      },
    );
  }

  void _listenMessages() {
    // Aplikasi sedang terbuka. Notifikasi tidak ditampilkan sistem,
    // jadi aplikasi sendiri yang menentukan tanggapannya.
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Pesan foreground: ${message.messageId}');
      debugPrint('Data pesan: ${message.data}');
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
      _showInAppBanner(message);
    });

    // Aplikasi berada di background, lalu notifikasi ditekan pengguna.
    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);
  }

  /// Menangani notifikasi yang membuka aplikasi dari keadaan tertutup.
  /// getInitialMessage() mengembalikan null jika aplikasi dibuka
  /// dengan cara biasa.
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

  /// Menjalankan navigasi notifikasi awal setelah Navigator siap (misalnya
  /// setelah SplashScreen selesai).
  void consumePendingInitialMessage() {
    final message = _pendingInitialMessage;
    if (message == null) return;
    _pendingInitialMessage = null;
    _handleMessageTap(message);
  }

  /// Menampilkan isi notifikasi di dalam aplikasi memakai SnackBar,
  /// lengkap dengan aksi untuk membuka item terkait.
  void _showInAppBanner(RemoteMessage message) {
    final overlayContext = navigatorKey.currentState?.overlay?.context;
    if (overlayContext == null) return;

    final title = message.notification?.title ?? 'Notifikasi baru';
    final hasNavigationData =
        message.data['itemId'] != null ||
        message.data['claimId'] != null ||
        message.data['type'] == 'matching';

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

  /// Membaca payload data lalu berpindah ke layar yang sesuai.
  /// Mendukung payload contoh modul (`type: detail`, `itemId`) maupun
  /// payload khusus Find!t (`type: barang_ditemukan` / `laporan_baru` / `matching`).
  void _handleMessageTap(RemoteMessage message) {
    final String? type = message.data['type'];
    final String? itemId = message.data['itemId'];
    final String? claimId = message.data['claimId'];

    if (type == 'chat' && claimId != null) {
      final claim = AppData.matchingService.claimById(claimId);
      if (claim == null || claim.status == ClaimStatus.approved) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.chat,
          arguments: claimId,
        );
        return;
      }
    }

    if ((type == 'detail' ||
            type == 'barang_ditemukan' ||
            type == 'laporan_baru') &&
        itemId != null) {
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

    // Notifikasi tanpa data yang dikenali cukup membuka halaman utama.
    debugPrint('Notifikasi tanpa data navigasi: ${message.data}');
  }

  void dispose() {
    _registrationSubscription?.cancel();
    installationId.dispose();
    authorizationStatus.dispose();
  }
}
