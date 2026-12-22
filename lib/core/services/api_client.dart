import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:find_it/core/models/item.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/core/services/secure_session_storage.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';

class ApiException implements Exception {
  const ApiException(
    this.statusCode,
    this.message, {
    this.code,
    this.email,
  });

  final int statusCode;
  final String message;
  final String? code;
  final String? email;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiLoginResult {
  const ApiLoginResult({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
  });

  final UserAccount user;
  final String accessToken;
  final String refreshToken;
  final String sessionId;
}

class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static const String _compileTimeBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://resolutions-tahoe-monte-architect.trycloudflare.com',
  );

  static const Duration _timeout = Duration(seconds: 15);
  final Map<String, Uint8List> _photoCache = {};

  final ValueNotifier<String> baseUrlNotifier = ValueNotifier<String>(
    _normalizeUrl(_compileTimeBaseUrl),
  );

  String get baseUrl => baseUrlNotifier.value;

  bool get isConfigured => baseUrl.isNotEmpty;

  static String _normalizeUrl(String raw) {
    var v = raw.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  Future<void> init() async {
    final defaultNormalized = _normalizeUrl(_compileTimeBaseUrl);
    final saved = await SecureSessionStorage.instance.readServerUrl();
    if (saved != null && saved.trim().isNotEmpty) {
      final normalizedSaved = _normalizeUrl(saved);
      if (normalizedSaved != defaultNormalized &&
          normalizedSaved.contains('.trycloudflare.com') &&
          defaultNormalized.isNotEmpty) {
        try {
          await http
              .get(
                _uri('/health', overrideBaseUrl: normalizedSaved),
                headers: _headers(jsonBody: false, withAuth: false),
              )
              .timeout(const Duration(seconds: 4))
              .then(_decodeResponse);
          baseUrlNotifier.value = normalizedSaved;
        } catch (_) {
          await setBaseUrl(defaultNormalized);
        }
      } else {
        baseUrlNotifier.value = normalizedSaved;
      }
    } else if (defaultNormalized.isNotEmpty) {
      baseUrlNotifier.value = defaultNormalized;
    }
  }

  Future<void> setBaseUrl(String rawUrl) async {
    final normalized = _normalizeUrl(rawUrl);
    baseUrlNotifier.value = normalized;
    await SecureSessionStorage.instance.saveServerUrl(normalized);
  }

  Map<String, String> _headers({bool jsonBody = true, bool withAuth = true}) {
    final map = <String, String>{
      HttpHeaders.acceptHeader: 'application/json',
    };
    if (jsonBody) {
      map[HttpHeaders.contentTypeHeader] = 'application/json; charset=UTF-8';
    }
    if (withAuth) {
      final token = AppSession.accessToken;
      if (token != null && token.isNotEmpty) {
        map[HttpHeaders.authorizationHeader] = 'Bearer $token';
      }
    }
    return map;
  }

  Uri _uri(String path, {String? overrideBaseUrl, Map<String, String>? query}) {
    final root = overrideBaseUrl != null
        ? _normalizeUrl(overrideBaseUrl)
        : baseUrl;
    if (root.isEmpty) {
      throw const ApiException(0, 'Alamat server backend belum diatur.');
    }
    final parsed = Uri.parse('$root$path');
    return query == null ? parsed : parsed.replace(queryParameters: query);
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    Map<String, dynamic> body = const {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {}
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    final message =
        (body['error'] as String?) ??
        (body['message'] as String?) ??
        'Permintaan gagal (HTTP ${response.statusCode}).';
    throw ApiException(
      response.statusCode,
      message,
      code: body['code'] as String?,
      email: body['email'] as String?,
    );
  }

  Future<Map<String, dynamic>> checkHealth({String? overrideBaseUrl}) async {
    final res = await http
        .get(
          _uri('/health', overrideBaseUrl: overrideBaseUrl),
          headers: _headers(jsonBody: false, withAuth: false),
        )
        .timeout(_timeout);
    return _decodeResponse(res);
  }

  Future<void> requestRegistrationOtp(String email) async {
    final res = await http
        .post(
          _uri('/api/auth/request-otp'),
          headers: _headers(withAuth: false),
          body: jsonEncode({'email': email}),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<String> verifyRegistrationOtp({
    required String email,
    required String otp,
  }) async {
    final res = await http
        .post(
          _uri('/api/auth/verify-registration-otp'),
          headers: _headers(withAuth: false),
          body: jsonEncode({'email': email, 'otp': otp}),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return (json['registrationToken'] as String?) ?? '';
  }

  Future<UserAccount> register(
    RegistrationData data, {
    required String registrationToken,
  }) async {
    final res = await http
        .post(
          _uri('/api/auth/register'),
          headers: _headers(withAuth: false),
          body: jsonEncode({
            'email': data.email,
            'registrationToken': registrationToken,
            'fullName': data.fullName,
            'campusId': data.campusId,
            'password': data.password,
          }),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _userFromJson(json['user'] as Map<String, dynamic>);
  }

  Future<ApiLoginResult> login({
    required String identity,
    required String password,
    String? fcmInstallationId,
    String deviceName = 'Android Find!t',
  }) async {
    final res = await http
        .post(
          _uri('/api/auth/login'),
          headers: _headers(withAuth: false),
          body: jsonEncode({
            'identity': identity,
            'password': password,
            'deviceName': deviceName,
            if (fcmInstallationId != null && fcmInstallationId.isNotEmpty)
              'fcmInstallationId': fcmInstallationId,
          }),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return ApiLoginResult(
      user: _userFromJson(json['user'] as Map<String, dynamic>),
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      sessionId: json['sessionId'] as String,
    );
  }

  Future<void> syncFcmToken(String fcmInstallationId) async {
    if (!isConfigured || !AppSession.isSignedIn) return;
    final token = AppSession.accessToken;
    if (token == null || token.isEmpty || fcmInstallationId.trim().isEmpty) {
      return;
    }
    try {
      final res = await http
          .post(
            _uri('/api/auth/fcm-token'),
            headers: _headers(),
            body: jsonEncode({
              'fcmInstallationId': fcmInstallationId.trim(),
              if (AppSession.sessionId != null)
                'sessionId': AppSession.sessionId,
            }),
          )
          .timeout(_timeout);
      _decodeResponse(res);
    } catch (e) {
      debugPrint('ApiClient.syncFcmToken failed: $e');
    }
  }

  Future<UserAccount> updateProfile({
    String? fullName,
    bool? matchAlertsEnabled,
  }) async {
    final res = await http
        .patch(
          _uri('/api/auth/profile'),
          headers: _headers(),
          body: jsonEncode({
            'fullName': ?fullName,
            'matchAlertsEnabled': ?matchAlertsEnabled,
          }),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _userFromJson(json['user'] as Map<String, dynamic>);
  }

  Future<void> requestPasswordReset(String email) async {
    final res = await http
        .post(
          _uri('/api/auth/forgot-password'),
          headers: _headers(withAuth: false),
          body: jsonEncode({'email': email}),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<void> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final res = await http
        .post(
          _uri('/api/auth/reset-password'),
          headers: _headers(withAuth: false),
          body: jsonEncode({
            'email': email,
            'otp': otp,
            'newPassword': newPassword,
          }),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<void> logout() async {
    if (!isConfigured || AppSession.accessToken == null) return;
    try {
      await http
          .post(
            _uri('/api/auth/logout'),
            headers: _headers(),
            body: jsonEncode({
              if (AppSession.refreshToken != null)
                'refreshToken': AppSession.refreshToken,
            }),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('ApiClient.logout failed: $e');
    }
  }

  Future<List<Item>> fetchReports() async {
    final res = await http
        .get(_uri('/api/reports'), headers: _headers(jsonBody: false))
        .timeout(_timeout);
    final json = _decodeResponse(res);
    final list = (json['reports'] as List<dynamic>? ?? const []);
    final items = <Item>[];
    for (final raw in list) {
      if (raw is Map<String, dynamic>) {
        final downloaded = await _downloadReportPhotos(raw);
        items.add(_itemFromJson(raw, localPhotos: downloaded));
      }
    }
    return items;
  }

  Future<List<Uint8List>> _downloadReportPhotos(
    Map<String, dynamic> reportJson,
  ) async {
    final rawPhotos = (reportJson['photos'] as List<dynamic>? ?? const []);
    if (rawPhotos.isEmpty) return const [];
    final result = <Uint8List>[];
    for (final entry in rawPhotos) {
      if (entry is! Map<String, dynamic>) continue;
      final relUrl = (entry['url'] as String?) ?? '';
      if (relUrl.isEmpty) continue;
      final cached = _photoCache[relUrl];
      if (cached != null) {
        result.add(cached);
        continue;
      }
      try {
        final uri = relUrl.startsWith('http')
            ? Uri.parse(relUrl)
            : _uri(relUrl);
        final resp = await http.get(uri).timeout(const Duration(seconds: 10));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          _photoCache[relUrl] = resp.bodyBytes;
          result.add(resp.bodyBytes);
        }
      } catch (_) {}
    }
    return result;
  }

  Future<Item> createReport(Item item) async {
    if (item.photos.isNotEmpty) {
      final request = http.MultipartRequest('POST', _uri('/api/reports'));
      final token = AppSession.accessToken;
      if (token != null && token.isNotEmpty) {
        request.headers[HttpHeaders.authorizationHeader] = 'Bearer $token';
      }
      request.headers[HttpHeaders.acceptHeader] = 'application/json';
      request.fields.addAll(_reportFields(item));
      for (var i = 0; i < item.photos.length && i < 3; i++) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'photos',
            item.photos[i],
            filename: 'photo_${DateTime.now().millisecondsSinceEpoch}_$i.jpg',
          ),
        );
      }
      final streamed = await request.send().timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      final json = _decodeResponse(response);
      return _itemFromJson(
        json['report'] as Map<String, dynamic>,
        localPhotos: item.photos,
      );
    }

    final res = await http
        .post(
          _uri('/api/reports'),
          headers: _headers(),
          body: jsonEncode(_reportJsonBody(item)),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _itemFromJson(json['report'] as Map<String, dynamic>);
  }

  Future<Item> updateReport(Item item) async {
    final res = await http
        .patch(
          _uri('/api/reports/${item.id}'),
          headers: _headers(),
          body: jsonEncode({
            'name': item.nameItem,
            'description': item.description,
            'locationText': item.location,
            'categoryId': _categoryToId(item.category),
            'colorId': _colorToId(item.color),
            'colorText': (item.color == null || item.color!.trim().isEmpty)
                ? null
                : item.color!.trim(),
            if (item.brand != null) 'brand': item.brand,
            if (item.keepingNote != null) 'keepingNote': item.keepingNote,
            if (item.latitude != null) 'latitude': item.latitude,
            if (item.longitude != null) 'longitude': item.longitude,
          }),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _itemFromJson(
      json['report'] as Map<String, dynamic>,
      localPhotos: item.photos,
    );
  }

  Future<void> deleteReport(String reportId) async {
    final res = await http
        .delete(
          _uri('/api/reports/$reportId'),
          headers: _headers(jsonBody: false),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<List<ItemMatch>> fetchMatches() async {
    final res = await http
        .get(_uri('/api/matches'), headers: _headers(jsonBody: false))
        .timeout(_timeout);
    final json = _decodeResponse(res);
    final list = (json['matches'] as List<dynamic>? ?? const []);
    return [
      for (final raw in list)
        if (raw is Map<String, dynamic>) _matchFromJson(raw),
    ];
  }

  Future<List<Claim>> fetchClaims() async {
    final res = await http
        .get(_uri('/api/claims'), headers: _headers(jsonBody: false))
        .timeout(_timeout);
    final json = _decodeResponse(res);
    final list = (json['claims'] as List<dynamic>? ?? const []);
    return [
      for (final raw in list)
        if (raw is Map<String, dynamic>) _claimFromJson(raw),
    ];
  }

  Future<Claim> createClaim({
    required String matchId,
    String? foundReportId,
    String? lostReportId,
    required String answers,
    required String reason,
    required String evidence,
  }) async {
    final res = await http
        .post(
          _uri('/api/claims'),
          headers: _headers(),
          body: jsonEncode({
            'matchId': matchId,
            if (foundReportId != null && foundReportId.isNotEmpty)
              'foundReportId': foundReportId,
            if (lostReportId != null && lostReportId.isNotEmpty)
              'lostReportId': lostReportId,
            'answers': answers,
            'reason': reason,
            'evidence': evidence,
          }),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _claimFromJson(json['claim'] as Map<String, dynamic>);
  }

  Future<void> decideClaim(String claimId, {required bool approve}) async {
    final res = await http
        .patch(
          _uri('/api/claims/$claimId/decide'),
          headers: _headers(),
          body: jsonEncode({'approve': approve}),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<void> revokeClaim(String claimId, {required String reason}) async {
    final res = await http
        .post(
          _uri('/api/claims/$claimId/revoke'),
          headers: _headers(),
          body: jsonEncode({'reason': reason}),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  Future<Claim> confirmResolution(String claimId) async {
    final res = await http
        .post(
          _uri('/api/claims/$claimId/confirm-resolution'),
          headers: _headers(),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    final rawClaim = json['claim'];
    if (rawClaim is! Map<String, dynamic>) {
      throw const FormatException(
        'Respons konfirmasi serah terima tidak berisi data klaim.',
      );
    }
    return _claimFromJson(rawClaim);
  }

  Future<List<ClaimComment>> fetchComments(String claimId) async {
    final res = await http
        .get(
          _uri('/api/claims/$claimId/comments'),
          headers: _headers(jsonBody: false),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    final list = (json['comments'] as List<dynamic>? ?? const []);
    return [
      for (final raw in list)
        if (raw is Map<String, dynamic>) _commentFromJson(raw),
    ];
  }

  Future<ClaimComment> sendComment(String claimId, String message) async {
    final res = await http
        .post(
          _uri('/api/claims/$claimId/comments'),
          headers: _headers(),
          body: jsonEncode({'message': message}),
        )
        .timeout(_timeout);
    final json = _decodeResponse(res);
    return _commentFromJson(json['comment'] as Map<String, dynamic>);
  }

  Future<void> reportAbuse(
    String claimId, {
    required AbuseReportReason reason,
    String? note,
  }) async {
    final mappedReason = switch (reason) {
      AbuseReportReason.extortion => 'extortion',
      AbuseReportReason.intimidation => 'harassment',
      AbuseReportReason.fakeClaim => 'fake',
      AbuseReportReason.other => 'other',
    };
    final res = await http
        .post(
          _uri('/api/claims/$claimId/report-abuse'),
          headers: _headers(),
          body: jsonEncode({
            'reason': mappedReason,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }),
        )
        .timeout(_timeout);
    _decodeResponse(res);
  }

  UserAccount _userFromJson(Map<String, dynamic> j) {
    final roleStr = (j['role'] as String?) ?? 'student';
    return UserAccount(
      serverId: j['id'] as String?,
      email: (j['email'] as String?) ?? '',
      campusId: j['campusId'] as String?,
      role: roleStr == 'staff' ? AccountRole.staff : AccountRole.student,
      fullName: (j['fullName'] as String?) ?? '',
      emailVerified: j['emailVerified'] == true,
      matchAlertsEnabled: j['matchAlertsEnabled'] != false,
      createdAt:
          DateTime.tryParse((j['createdAt'] as String?) ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> _reportJsonBody(Item item) => {
    'type': item.isFound ? 'found' : 'lost',
    'name': item.nameItem,
    'description': item.description,
    'categoryId': _categoryToId(item.category),
    if (_colorToId(item.color) != null) 'colorId': _colorToId(item.color),
    if (item.color != null && item.color!.trim().isNotEmpty)
      'colorText': item.color!.trim(),
    if (item.brand != null && item.brand!.trim().isNotEmpty)
      'brand': item.brand!.trim(),
    'locationText': item.location,
    if (item.latitude != null) 'latitude': item.latitude,
    if (item.longitude != null) 'longitude': item.longitude,
    'isLocationApproximate': item.isLocationApproximate,
    'eventStart': (item.eventDate ?? DateTime.now()).toIso8601String(),
    if (item.eventEndDate != null)
      'eventEnd': item.eventEndDate!.toIso8601String(),
    if (item.keeping != null)
      'keeping': item.keeping == ItemKeeping.atSecurityPost
          ? 'at_security_post'
          : 'with_finder',
    if (item.keepingNote != null && item.keepingNote!.trim().isNotEmpty)
      'keepingNote': item.keepingNote!.trim(),
    'hasUnverifiedPhoto': item.hasUnverifiedPhoto,
    if (item.verificationDetails.isNotEmpty)
      'secretDetail': item.verificationDetails.join('\n'),
    'noSecretDeclared': item.verificationDetails.isEmpty,
  };

  Map<String, String> _reportFields(Item item) {
    final body = _reportJsonBody(item);
    return {
      for (final e in body.entries)
        if (e.value != null) e.key: e.value.toString(),
    };
  }

  Item _itemFromJson(
    Map<String, dynamic> j, {
    List<Uint8List> localPhotos = const [],
  }) {
    final isFound = (j['type'] as String?) == 'found';
    final loc = (j['location_text'] as String?) ?? '';
    final statusStr = (j['status'] as String?) ?? 'active';
    final status = switch (statusStr) {
      'in_verification' => ReportStatus.inVerification,
      'resolved' => ReportStatus.resolved,
      'expired' => ReportStatus.expired,
      'removed' => ReportStatus.removed,
      _ => ReportStatus.active,
    };
    final keepingStr = j['keeping'] as String?;
    final keeping = switch (keepingStr) {
      'with_finder' => ItemKeeping.withFinder,
      'at_security_post' => ItemKeeping.atSecurityPost,
      _ => null,
    };

    final editsRaw = (j['editHistory'] as List<dynamic>? ?? const []);
    final edits = <ReportEdit>[
      for (final e in editsRaw)
        if (e is Map<String, dynamic>)
          ReportEdit(
            at: DateTime.tryParse((e['at'] as String?) ?? '') ?? DateTime.now(),
            fields: ((e['fields'] as List<dynamic>?) ?? const [])
                .map((x) => x.toString())
                .toList(),
          ),
    ];

    final priv = j['privateDetail'] as Map<String, dynamic>?;
    final secret = (priv?['secret_detail'] as String?)?.trim() ?? '';
    final customColor = (j['legacy_color_text'] as String?)?.trim();

    return Item(
      id: (j['id'] as String?) ?? '',
      nameItem: (j['name'] as String?) ?? '',
      subtitle: '${isFound ? 'Ditemukan' : 'Hilang'} di $loc',
      description: (j['description'] as String?) ?? '',
      location: loc,
      isFound: isFound,
      category: _idToCategory((j['category_id'] as String?) ?? 'other'),
      eventDate: DateTime.tryParse((j['event_start'] as String?) ?? ''),
      eventEndDate: DateTime.tryParse((j['event_end'] as String?) ?? ''),
      photos: localPhotos,
      assetPath: j['asset_path'] as String?,
      iconCategory: j['icon_category'] as String?,
      color: (customColor != null && customColor.isNotEmpty)
          ? customColor
          : _idToColor(j['color_id'] as String?),
      brand: j['brand'] as String?,
      reporter: (j['owner_name'] as String?) ?? 'Sivitas Unand',
      ownerId: j['owner_id'] as String?,
      verificationDetails: secret.isEmpty ? const [] : secret.split('\n'),
      latitude: _toDouble(j['latitude']),
      longitude: _toDouble(j['longitude']),
      isLocationApproximate:
          j['is_location_approximate'] == 1 ||
          j['is_location_approximate'] == true,
      status: status,
      keeping: keeping,
      keepingNote: j['keeping_note'] as String?,
      hasUnverifiedPhoto:
          j['has_unverified_photo'] == 1 || j['has_unverified_photo'] == true,
      createdAt: DateTime.tryParse((j['created_at'] as String?) ?? ''),
      updatedAt: DateTime.tryParse((j['updated_at'] as String?) ?? ''),
      expiresAt: DateTime.tryParse((j['expires_at'] as String?) ?? ''),
      closedReason: j['closed_reason'] as String?,
      editHistory: edits,
    );
  }

  ItemMatch _matchFromJson(Map<String, dynamic> j) {
    final statusStr = (j['status'] as String?) ?? 'suggested';
    final status = switch (statusStr) {
      'viewed' => MatchStatus.viewed,
      'dismissed' => MatchStatus.dismissed,
      'claimed' => MatchStatus.claimed,
      _ => MatchStatus.suggested,
    };
    return ItemMatch(
      id: (j['id'] as String?) ?? '',
      lostItemId: (j['lost_report_id'] as String?) ?? '',
      foundItemId: (j['found_report_id'] as String?) ?? '',
      textScore: _toDouble(j['text_score']) ?? 0,
      locationScore: _toDouble(j['location_score']) ?? 0,
      timeScore: _toDouble(j['time_score']) ?? 0,
      categoryMultiplier: _toDouble(j['category_multiplier']) ?? 1,
      score: _toDouble(j['score']) ?? 0,
      status: status,
    );
  }

  Claim _claimFromJson(Map<String, dynamic> j) {
    final statusStr = (j['status'] as String?) ?? 'pending';
    final status = switch (statusStr) {
      'approved' => ClaimStatus.approved,
      'rejected' => ClaimStatus.rejected,
      'cancelled' => ClaimStatus.cancelled,
      _ => ClaimStatus.pending,
    };
    return Claim(
      id: (j['id'] as String?) ?? '',
      matchId: (j['match_id'] as String?) ?? '',
      foundItemId: (j['found_report_id'] as String?) ?? '',
      claimantId: (j['claimant_id'] as String?) ?? '',
      answers: (j['answers'] as String?) ?? '',
      reason: (j['reason'] as String?) ?? '',
      evidence: (j['evidence'] as String?) ?? '',
      status: status,
      createdAt:
          DateTime.tryParse((j['created_at'] as String?) ?? '') ??
          DateTime.now(),
      decidedAt: DateTime.tryParse((j['decided_at'] as String?) ?? ''),
      claimantConfirmedResolution: j['claimant_confirmed_at'] != null,
      ownerConfirmedResolution: j['owner_confirmed_at'] != null,
    );
  }

  ClaimComment _commentFromJson(Map<String, dynamic> j) {
    return ClaimComment(
      id: (j['id'] as String?) ?? '',
      claimId: (j['claim_id'] as String?) ?? '',
      senderId: (j['sender_id'] as String?) ?? '',
      message: (j['message'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((j['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }

  static double? _toDouble(Object? v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static const Map<String, String> _categoryMap = {
    'wallet_card': 'Dompet & Kartu',
    'bag': 'Tas & Ransel',
    'electronics': 'Elektronik',
    'keys_vehicle': 'Kunci & Kendaraan',
    'docs_study': 'Dokumen & Perlengkapan Kuliah',
    'apparel': 'Pakaian & Aksesori',
    'drinkware': 'Botol & Perlengkapan Makan',
    'worship': 'Perlengkapan Ibadah',
    'sports': 'Perlengkapan Olahraga',
    'other': 'Lainnya',
  };

  static String _categoryToId(String label) {
    for (final e in _categoryMap.entries) {
      if (e.value.toLowerCase() == label.trim().toLowerCase()) return e.key;
    }
    return 'other';
  }

  static String _idToCategory(String id) => _categoryMap[id] ?? 'Lainnya';

  static const Map<String, String> _colorMap = {
    'black': 'Hitam',
    'white': 'Putih',
    'grey': 'Abu-abu',
    'silver': 'Silver',
    'brown': 'Coklat',
    'blue': 'Biru',
    'navy': 'Biru Navy',
    'green': 'Hijau',
    'red': 'Merah',
    'yellow': 'Kuning',
    'pink': 'Merah Muda',
    'purple': 'Ungu',
  };

  static String? _colorToId(String? label) {
    if (label == null || label.trim().isEmpty) return null;
    final lower = label.trim().toLowerCase();
    for (final e in _colorMap.entries) {
      if (e.value.toLowerCase() == lower || e.key == lower) return e.key;
    }
    return null;
  }

  static String? _idToColor(String? id) => id == null ? null : _colorMap[id];
}
