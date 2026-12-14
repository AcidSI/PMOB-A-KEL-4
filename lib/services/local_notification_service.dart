import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:latlong2/latlong.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/core/data/local_database.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/core/services/secure_session_storage.dart';
import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/services/report_notification_service.dart';

const String _chatReplyPortName = 'findit_chat_reply_port';
const String _replyChatActionId = 'reply_chat';
const String _openChatActionId = 'open_chat';

@pragma('vm:entry-point')
Future<void> localNotificationBackgroundHandler(
  NotificationResponse response,
) async {
  if (response.actionId != _replyChatActionId) return;
  final replyText = response.input?.trim() ?? '';
  final rawPayload = response.payload;
  if (replyText.isEmpty || rawPayload == null || rawPayload.isEmpty) return;

  try {
    final map = jsonDecode(rawPayload) as Map<String, dynamic>;
    final claimId = map['claimId'] as String?;
    final itemName = map['itemName'] as String? ?? 'Barang Terverifikasi';
    if (claimId == null || claimId.isEmpty) return;

    final mainPort = IsolateNameServer.lookupPortByName(_chatReplyPortName);
    if (mainPort != null) {
      mainPort.send({
        'claimId': claimId,
        'itemName': itemName,
        'message': replyText,
        'notificationId': response.id,
      });
      return;
    }

    WidgetsFlutterBinding.ensureInitialized();
    final db = LocalDatabase.instance;
    await db.init();
    final claims = await db.loadClaims();
    Claim? targetClaim;
    for (final entry in claims) {
      if (entry.id == claimId) {
        targetClaim = entry;
        break;
      }
    }
    if (targetClaim == null || targetClaim.status != ClaimStatus.approved) {
      return;
    }

    final savedEmail = await SecureSessionStorage.instance.readSessionEmail();
    final senderId = savedEmail != null && savedEmail.isNotEmpty
        ? 'user:$savedEmail'
        : targetClaim.claimantId;

    final comment = ClaimComment(
      id: 'comment-bg-${DateTime.now().millisecondsSinceEpoch}',
      claimId: claimId,
      senderId: senderId,
      message: replyText,
      createdAt: DateTime.now(),
    );
    await db.saveComment(comment);

    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.show(
      id: response.id ?? LocalNotificationService.notificationIdForClaim(claimId),
      title: 'Balasan terkirim · $itemName',
      body: 'Anda: $replyText',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'findit_chat_channel',
          'Chat Serah Terima (Terverifikasi)',
          channelDescription:
              'Pesan chat serah terima barang setelah klaim diverifikasi penemu.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          onlyAlertOnce: true,
          color: Color(0xFF0A5934),
        ),
      ),
      payload: rawPayload,
    );
  } catch (e) {
    debugPrint('Gagal memproses balasan notifikasi latar belakang: $e');
  }
}

class LocalNotificationService implements LocalNotificationGateway {
  LocalNotificationService(this.navigatorKey);

  final GlobalKey<NavigatorState> navigatorKey;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final LocationService _locationService = const LocationService();

  bool _initialized = false;
  int _nextNotificationId = 1000;
  String? _pendingLaunchPayload;
  LatLng? _lastKnownUserLocation;
  double _activeRadiusMeters = 500.0;
  final Set<String> _sentRadiusKeys = {};
  ReceivePort? _replyPort;

  bool get hasPendingLaunchPayload => _pendingLaunchPayload != null;

  static int notificationIdForClaim(String claimId) =>
      20000 + (claimId.hashCode.abs() % 50000);

  static const _reportingChannel = AndroidNotificationDetails(
    'findit_reporting_channel',
    'Pelaporan Barang (Modul 1)',
    channelDescription:
        'Notifikasi publikasi, pembaruan, penghapusan, dan masa berlaku laporan.',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF0A5934),
  );

  static const _locationChannel = AndroidNotificationDetails(
    'findit_location_channel',
    'Radius Lokasi Kampus (Modul 2)',
    channelDescription:
        'Notifikasi laporan barang hilang/temuan di sekitar radius lokasi GPS.',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF0A5934),
  );

  static const _matchingChannel = AndroidNotificationDetails(
    'findit_matching_channel',
    'Pencocokan & Klaim (Modul 3)',
    channelDescription:
        'Notifikasi potensi kecocokan barang dan status verifikasi klaim.',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF0A5934),
  );

  static const _chatWithReplyChannel = AndroidNotificationDetails(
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
        _replyChatActionId,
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
        _openChatActionId,
        'Buka Chat',
        showsUserInterface: true,
      ),
    ],
  );

  Future<void> init() async {
    if (kIsWeb || _initialized) return;
    try {
      _registerMainReplyPort();

      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
        linux: LinuxInitializationSettings(defaultActionName: 'Buka Find!t'),
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onNotificationResponse,
        onDidReceiveBackgroundNotificationResponse:
            localNotificationBackgroundHandler,
      );

      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final response = launchDetails?.notificationResponse;
        if (response != null) {
          if (response.actionId == _replyChatActionId) {
            await _onNotificationResponse(response);
          } else if (response.payload != null && response.payload!.isNotEmpty) {
            if (navigatorKey.currentState != null) {
              _handlePayload(response.payload);
            } else {
              _pendingLaunchPayload = response.payload;
            }
          }
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('LocalNotificationService.init skipped: $e');
    }
  }

  void _registerMainReplyPort() {
    IsolateNameServer.removePortNameMapping(_chatReplyPortName);
    final port = ReceivePort();
    _replyPort = port;
    IsolateNameServer.registerPortWithName(port.sendPort, _chatReplyPortName);
    port.listen((dynamic data) {
      if (data is Map) {
        final claimId = data['claimId'] as String?;
        final itemName = data['itemName'] as String? ?? 'Barang Terverifikasi';
        final message = data['message'] as String?;
        final notificationId = data['notificationId'] as int?;
        if (claimId != null && message != null) {
          unawaited(
            _processInlineChatReply(
              claimId: claimId,
              itemName: itemName,
              replyText: message,
              notificationId: notificationId,
            ),
          );
        }
      }
    });
  }

  Future<void> _onNotificationResponse(NotificationResponse response) async {
    if (response.actionId == _replyChatActionId) {
      final replyText = response.input?.trim() ?? '';
      final rawPayload = response.payload;
      if (replyText.isEmpty || rawPayload == null) return;
      try {
        final map = jsonDecode(rawPayload) as Map<String, dynamic>;
        final claimId = map['claimId'] as String?;
        final itemName = map['itemName'] as String? ?? 'Barang Terverifikasi';
        if (claimId != null) {
          await _processInlineChatReply(
            claimId: claimId,
            itemName: itemName,
            replyText: replyText,
            notificationId: response.id,
          );
        }
      } catch (e) {
        debugPrint('Gagal memproses balasan langsung: $e');
      }
      return;
    }
    _handlePayload(response.payload);
  }

  Future<void> _processInlineChatReply({
    required String claimId,
    required String itemName,
    required String replyText,
    int? notificationId,
  }) async {
    final claim = AppData.matchingService.claimById(claimId);
    if (claim == null || claim.status != ClaimStatus.approved) return;

    final senderId = AppSession.userId ?? claim.claimantId;
    try {
      AppData.matchingService.addComment(
        claimId: claimId,
        senderId: senderId,
        message: replyText,
      );
      if (_initialized && !kIsWeb) {
        await _plugin.show(
          id: notificationId ?? notificationIdForClaim(claimId),
          title: 'Balasan terkirim · $itemName',
          body: 'Anda: $replyText',
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'findit_chat_channel',
              'Chat Serah Terima (Terverifikasi)',
              channelDescription:
                  'Pesan chat serah terima barang setelah klaim diverifikasi penemu.',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              onlyAlertOnce: true,
              color: Color(0xFF0A5934),
            ),
          ),
          payload: jsonEncode({
            'route': AppRoutes.chat,
            'claimId': claimId,
            'itemName': itemName,
          }),
        );
      }
    } catch (e) {
      debugPrint('Balasan chat notifikasi ditolak: $e');
    }
  }

  void consumePendingLaunchPayload() {
    final payload = _pendingLaunchPayload;
    if (payload == null) return;
    _pendingLaunchPayload = null;
    _handlePayload(payload);
  }

  @override
  Future<void> show(ReportNotice notice) async {
    final payloadMap = <String, Object>{
      'route': notice.itemId != null ? AppRoutes.detail : AppRoutes.myReports,
    };
    if (notice.itemId != null) payloadMap['itemId'] = notice.itemId!;
    final payload = jsonEncode(payloadMap);
    await _dispatch(
      title: notice.title,
      body: notice.body,
      androidDetails: _reportingChannel,
      payload: payload,
    );
  }

  Future<void> notifyReportLifecycle(
    Item item,
    ReportLifecycleAction action,
  ) async {
    final currentUser = AppSession.userId;
    final isMine = currentUser == null || item.isOwnedBy(currentUser);

    if (isMine) {
      final typeLabel = item.isFound ? 'temuan' : 'kehilangan';
      final (String title, String body, String route, String? itemId) =
          switch (action) {
            ReportLifecycleAction.created => (
              'Laporan berhasil dipublikasikan',
              'Laporan $typeLabel "${item.nameItem}" di ${item.location} sudah aktif.',
              AppRoutes.detail,
              item.id,
            ),
            ReportLifecycleAction.updated => (
              'Laporan berhasil diperbarui',
              'Perubahan pada "${item.nameItem}" telah disimpan.',
              AppRoutes.detail,
              item.id,
            ),
            ReportLifecycleAction.deleted => (
              'Laporan dihapus',
              'Laporan "${item.nameItem}" telah dihapus dari daftar publik.',
              AppRoutes.myReports,
              null,
            ),
            ReportLifecycleAction.closed => (
              'Laporan ditutup',
              'Status "${item.nameItem}" diubah menjadi selesai/ditutup.',
              AppRoutes.detail,
              item.id,
            ),
            ReportLifecycleAction.extended => (
              'Masa berlaku diperpanjang',
              'Laporan "${item.nameItem}" aktif kembali.',
              AppRoutes.detail,
              item.id,
            ),
            ReportLifecycleAction.restored => (
              'Laporan dipulihkan',
              'Laporan "${item.nameItem}" dikembalikan ke daftar aktif.',
              AppRoutes.detail,
              item.id,
            ),
          };

      final payloadMap = <String, Object>{'route': route};
      if (itemId != null) payloadMap['itemId'] = itemId;
      await _dispatch(
        title: title,
        body: body,
        androidDetails: _reportingChannel,
        payload: jsonEncode(payloadMap),
      );
    }

    if (action == ReportLifecycleAction.created && !isMine) {
      await checkNewItemAgainstUserRadius(item);
    }
  }

  void updateUserLocationContext(LatLng position, {double? radiusMeters}) {
    _lastKnownUserLocation = position;
    if (radiusMeters != null) _activeRadiusMeters = radiusMeters;
  }

  Future<void> notifyNearbyReports({
    required LatLng userPosition,
    required List<Item> nearbyItems,
    required double radiusMeters,
  }) async {
    updateUserLocationContext(userPosition, radiusMeters: radiusMeters);
    final activeNearby = nearbyItems
        .where((item) => item.status == ReportStatus.active)
        .toList();
    if (activeNearby.isEmpty) return;

    final key =
        '${radiusMeters.round()}:${activeNearby.map((e) => e.id).join(',')}';
    if (!_sentRadiusKeys.add(key)) return;

    final first = activeNearby.first;
    final count = activeNearby.length;
    final title = count == 1
        ? 'Laporan di sekitar Anda (≤ ${radiusMeters.round()} m)'
        : '$count laporan di sekitar Anda (≤ ${radiusMeters.round()} m)';
    final body = count == 1
        ? '${first.isFound ? "Temuan" : "Kehilangan"}: "${first.nameItem}" di ${first.location}.'
        : 'Termasuk "${first.nameItem}" di ${first.location}. Ketuk untuk melihat di peta.';

    final payloadMap = <String, Object>{
      'route': count == 1 ? AppRoutes.detail : AppRoutes.mapDiscovery,
      'itemId': first.id,
    };

    await _dispatch(
      title: title,
      body: body,
      androidDetails: _locationChannel,
      payload: jsonEncode(payloadMap),
    );
  }

  Future<void> checkNewItemAgainstUserRadius(Item item) async {
    final userPos = _lastKnownUserLocation;
    if (userPos == null || item.status != ReportStatus.active) return;

    final coords = item.hasCoordinates
        ? LatLng(item.latitude!, item.longitude!)
        : LatLng(
            CampusLocations.getCoordinates(
              item.location,
              fallbackSeed: item.id,
            ).latitude,
            CampusLocations.getCoordinates(
              item.location,
              fallbackSeed: item.id,
            ).longitude,
          );
    final distance = _locationService.distanceBetween(userPos, coords);
    if (distance > _activeRadiusMeters) return;

    final distLabel = _locationService.formatDistance(distance);
    await _dispatch(
      title: 'Laporan baru di dekat lokasi Anda ($distLabel)',
      body:
          '${item.isFound ? "Temuan" : "Kehilangan"} "${item.nameItem}" di ${item.location}.',
      androidDetails: _locationChannel,
      payload: jsonEncode({'route': AppRoutes.detail, 'itemId': item.id}),
    );
  }

  Future<void> notifyMatchingEvent(
    ModuleNotification notice, {
    String? matchId,
    String? claimId,
    String? itemId,
  }) async {
    final currentUser = AppSession.userId;
    if (currentUser == null || notice.recipientId != currentUser) return;
    if (!AppSession.matchAlertsEnabled) return;

    final resolvedClaimId = claimId ?? notice.claimId;
    final resolvedMatchId = matchId ?? notice.matchId;
    final resolvedItemId = itemId ?? notice.itemId;

    String targetRoute = AppRoutes.matches;
    if (resolvedClaimId != null && resolvedClaimId.isNotEmpty) {
      targetRoute = AppRoutes.claimDetail;
    } else if (resolvedMatchId != null && resolvedMatchId.isNotEmpty) {
      targetRoute = AppRoutes.matchDetail;
    } else if (resolvedItemId != null && resolvedItemId.isNotEmpty) {
      targetRoute = AppRoutes.detail;
    }

    final payloadMap = <String, Object>{'route': targetRoute};
    if (resolvedMatchId != null) payloadMap['matchId'] = resolvedMatchId;
    if (resolvedClaimId != null) payloadMap['claimId'] = resolvedClaimId;
    if (resolvedItemId != null) payloadMap['itemId'] = resolvedItemId;
    await _dispatch(
      title: notice.title,
      body: notice.message,
      androidDetails: _matchingChannel,
      payload: jsonEncode(payloadMap),
    );
  }

  Future<void> showRemotePushNotification({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    final type = data['type']?.toString();
    final claimId = data['claimId']?.toString();
    final matchId = data['matchId']?.toString();
    final itemId = data['itemId']?.toString();

    String route = AppRoutes.matches;
    if (type == 'chat' && claimId != null && claimId.isNotEmpty) {
      route = AppRoutes.chat;
    } else if (claimId != null && claimId.isNotEmpty) {
      route = AppRoutes.claimDetail;
    } else if (matchId != null && matchId.isNotEmpty) {
      route = AppRoutes.matchDetail;
    } else if (itemId != null && itemId.isNotEmpty) {
      route = AppRoutes.detail;
    }

    final payloadMap = <String, Object>{
      'route': route,
      if (claimId != null && claimId.isNotEmpty) 'claimId': claimId,
      if (matchId != null && matchId.isNotEmpty) 'matchId': matchId,
      if (itemId != null && itemId.isNotEmpty) 'itemId': itemId,
    };

    await _dispatch(
      title: title,
      body: body,
      androidDetails: _matchingChannel,
      payload: jsonEncode(payloadMap),
    );
  }

  Future<void> showVerifiedChatNotification({
    required String claimId,
    required String itemName,
    required String senderLabel,
    required String messageText,
    String? recipientId,
    bool bypassLocalClaimCheck = false,
  }) async {
    if (!_initialized || kIsWeb) return;

    if (!bypassLocalClaimCheck) {
      final claim = AppData.matchingService.claimById(claimId);
      if (claim == null || claim.status != ClaimStatus.approved) return;
    }

    final currentUser = AppSession.userId;
    if (recipientId != null &&
        currentUser != null &&
        recipientId != currentUser) {
      return;
    }

    try {
      await _plugin.show(
        id: notificationIdForClaim(claimId),
        title: '$senderLabel · $itemName',
        body: messageText,
        notificationDetails: const NotificationDetails(
          android: _chatWithReplyChannel,
          iOS: DarwinNotificationDetails(),
        ),
        payload: jsonEncode({
          'route': AppRoutes.chat,
          'claimId': claimId,
          'itemName': itemName,
        }),
      );
    } catch (e) {
      debugPrint('Gagal menampilkan notifikasi chat: $e');
    }
  }

  Future<void> _dispatch({
    required String title,
    required String body,
    required AndroidNotificationDetails androidDetails,
    String? payload,
  }) async {
    if (!_initialized || kIsWeb) return;
    try {
      await _plugin.show(
        id: _nextNotificationId++,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: const DarwinNotificationDetails(),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('LocalNotificationService._dispatch skipped: $e');
    }
  }

  void _handlePayload(String? rawPayload) {
    if (rawPayload == null || rawPayload.isEmpty) return;
    try {
      final map = jsonDecode(rawPayload) as Map<String, dynamic>;
      final route = map['route'] as String?;
      final itemId = map['itemId'] as String?;
      final claimId = map['claimId'] as String?;
      final matchId = map['matchId'] as String?;

      if (route == AppRoutes.chat && claimId != null && claimId.isNotEmpty) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.chat,
          arguments: claimId,
        );
      } else if ((route == AppRoutes.claimDetail ||
              (route == AppRoutes.matches &&
                  claimId != null &&
                  claimId.isNotEmpty)) &&
          claimId != null &&
          claimId.isNotEmpty) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.claimDetail,
          arguments: claimId,
        );
      } else if ((route == AppRoutes.matchDetail ||
              (route == AppRoutes.matches &&
                  matchId != null &&
                  matchId.isNotEmpty)) &&
          matchId != null &&
          matchId.isNotEmpty) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.matchDetail,
          arguments: matchId,
        );
      } else if (route == AppRoutes.detail &&
          itemId != null &&
          itemId.isNotEmpty) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.detail,
          arguments: itemId,
        );
      } else if (route == AppRoutes.mapDiscovery) {
        final selected = itemId == null
            ? null
            : AppData.repository.findById(itemId);
        navigatorKey.currentState?.pushNamed(
          AppRoutes.mapDiscovery,
          arguments: selected,
        );
      } else if (route == AppRoutes.matches) {
        navigatorKey.currentState?.pushNamed(
          AppRoutes.matches,
          arguments: AppData.matchingService,
        );
      } else if (route == AppRoutes.myReports) {
        navigatorKey.currentState?.pushNamed(AppRoutes.myReports);
      }
    } catch (e) {
      debugPrint('Gagal membaca payload notifikasi lokal: $e');
    }
  }

  void dispose() {
    IsolateNameServer.removePortNameMapping(_chatReplyPortName);
    _replyPort?.close();
    _replyPort = null;
  }
}
