import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/models/user_account.dart';
import 'package:find_it/modules/matching_claim/models/claim.dart';
import 'package:find_it/modules/matching_claim/models/match.dart';
import 'package:find_it/modules/reporting/data/report_draft_store.dart';

typedef PersistedAccountRecord = ({UserAccount account, String password});

class LocalDatabase {
  LocalDatabase._();

  static final LocalDatabase instance = LocalDatabase._();

  static const _dbName = 'find_it_local.db';
  static const _dbVersion = 3;

  Database? _db;

  bool get isReady => _db != null && _db!.isOpen;

  Future<void> init() async {
    if (kIsWeb || isReady) return;
    try {
      final dbDir = await getDatabasesPath();
      final dbPath = p.join(dbDir, _dbName);
      _db = await openDatabase(
        dbPath,
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    } catch (e) {
      debugPrint('LocalDatabase.init skipped: $e');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE report_drafts (
        is_found INTEGER PRIMARY KEY,
        payload_json TEXT NOT NULL,
        saved_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE report_draft_photos (
        is_found INTEGER NOT NULL,
        position INTEGER NOT NULL,
        bytes BLOB NOT NULL,
        PRIMARY KEY (is_found, position)
      )
    ''');
    await db.execute('''
      CREATE TABLE local_users (
        email TEXT PRIMARY KEY,
        campus_id TEXT,
        role TEXT NOT NULL,
        full_name TEXT NOT NULL,
        email_verified INTEGER NOT NULL,
        match_alerts_enabled INTEGER NOT NULL,
        password TEXT NOT NULL,
        avatar BLOB,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE local_reports (
        id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE local_report_photos (
        report_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        bytes BLOB NOT NULL,
        PRIMARY KEY (report_id, position)
      )
    ''');
    await db.execute('''
      CREATE TABLE local_claims (
        id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE local_claim_comments (
        id TEXT PRIMARY KEY,
        claim_id TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        message TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE local_match_states (
        match_id TEXT PRIMARY KEY,
        status TEXT NOT NULL
      )
    ''');
    await _createAbuseReportsTable(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createAbuseReportsTable(db);
    }
    if (oldVersion < 3) {
      await db.execute('''
        DELETE FROM local_reports
         WHERE id NOT LIKE 'rpt-%'
            OR payload_json LIKE '%"ownerId":"reporter:%'
            OR payload_json LIKE '%"ownerId":"user:%'
      ''');
      await db.execute('''
        DELETE FROM local_report_photos
         WHERE report_id NOT IN (SELECT id FROM local_reports)
      ''');
      await db.execute('''
        DELETE FROM local_claims
         WHERE id LIKE 'claim-%'
            OR payload_json LIKE '%"foundItemId":"found-%'
      ''');
      await db.execute('''
        DELETE FROM local_claim_comments
         WHERE claim_id NOT IN (SELECT id FROM local_claims)
      ''');
      await db.delete('local_match_states');
    }
  }

  Future<void> _createAbuseReportsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS local_abuse_reports (
        id TEXT PRIMARY KEY,
        claim_id TEXT NOT NULL,
        report_id TEXT NOT NULL,
        reporter_id TEXT NOT NULL,
        reported_user_id TEXT NOT NULL,
        reason TEXT NOT NULL,
        note TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<Map<bool, ReportDraft>> loadDrafts() async {
    final db = _db;
    if (db == null) return {};
    final rows = await db.query('report_drafts');
    final photoRows = await db.query(
      'report_draft_photos',
      orderBy: 'position ASC',
    );
    final photosByType = <int, List<Uint8List>>{};
    for (final row in photoRows) {
      final key = row['is_found'] as int;
      final bytes = row['bytes'] as Uint8List;
      (photosByType[key] ??= []).add(bytes);
    }

    final result = <bool, ReportDraft>{};
    for (final row in rows) {
      final keyInt = row['is_found'] as int;
      final isFound = keyInt == 1;
      final map = jsonDecode(row['payload_json'] as String)
          as Map<String, dynamic>;
      final keepingName = map['keeping'] as String?;
      ItemKeeping? keeping;
      if (keepingName != null) {
        for (final entry in ItemKeeping.values) {
          if (entry.name == keepingName) keeping = entry;
        }
      }
      result[isFound] = ReportDraft(
        isFound: isFound,
        name: map['name'] as String? ?? '',
        description: map['description'] as String? ?? '',
        location: map['location'] as String? ?? '',
        category: map['category'] as String?,
        category2: map['category2'] as String?,
        color: map['color'] as String? ?? '',
        brand: map['brand'] as String? ?? '',
        secretDetail: map['secretDetail'] as String? ?? '',
        keepingNote: map['keepingNote'] as String? ?? '',
        noSecretDetail: map['noSecretDetail'] as bool? ?? false,
        keeping: keeping,
        latitude: (map['latitude'] as num?)?.toDouble(),
        longitude: (map['longitude'] as num?)?.toDouble(),
        isLocationApproximate: map['isLocationApproximate'] as bool? ?? false,
        eventStart: DateTime.parse(map['eventStart'] as String),
        eventEnd: map['eventEnd'] == null
            ? null
            : DateTime.parse(map['eventEnd'] as String),
        galleryPhotos: photosByType[keyInt] ?? const [],
        savedAt: DateTime.parse(row['saved_at'] as String),
      );
    }
    return result;
  }

  Future<void> saveDraft(ReportDraft draft) async {
    final db = _db;
    if (db == null) return;
    final keyInt = draft.isFound ? 1 : 0;
    final payload = jsonEncode({
      'name': draft.name,
      'description': draft.description,
      'location': draft.location,
      'category': draft.category,
      'category2': draft.category2,
      'color': draft.color,
      'brand': draft.brand,
      'secretDetail': draft.secretDetail,
      'keepingNote': draft.keepingNote,
      'noSecretDetail': draft.noSecretDetail,
      'keeping': draft.keeping?.name,
      'latitude': draft.latitude,
      'longitude': draft.longitude,
      'isLocationApproximate': draft.isLocationApproximate,
      'eventStart': draft.eventStart.toIso8601String(),
      'eventEnd': draft.eventEnd?.toIso8601String(),
    });
    await db.transaction((txn) async {
      await txn.insert(
        'report_drafts',
        {
          'is_found': keyInt,
          'payload_json': payload,
          'saved_at': draft.savedAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'report_draft_photos',
        where: 'is_found = ?',
        whereArgs: [keyInt],
      );
      for (var i = 0; i < draft.galleryPhotos.length; i++) {
        await txn.insert('report_draft_photos', {
          'is_found': keyInt,
          'position': i,
          'bytes': draft.galleryPhotos[i],
        });
      }
    });
  }

  Future<void> deleteDraft({required bool isFound}) async {
    final db = _db;
    if (db == null) return;
    final keyInt = isFound ? 1 : 0;
    await db.transaction((txn) async {
      await txn.delete(
        'report_drafts',
        where: 'is_found = ?',
        whereArgs: [keyInt],
      );
      await txn.delete(
        'report_draft_photos',
        where: 'is_found = ?',
        whereArgs: [keyInt],
      );
    });
  }

  Future<List<PersistedAccountRecord>> loadUsers() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('local_users');
    return [
      for (final row in rows)
        (
          account: UserAccount(
            email: row['email'] as String,
            campusId: row['campus_id'] as String?,
            role: (row['role'] as String) == AccountRole.staff.name
                ? AccountRole.staff
                : AccountRole.student,
            fullName: row['full_name'] as String,
            emailVerified: (row['email_verified'] as int) == 1,
            matchAlertsEnabled: (row['match_alerts_enabled'] as int) == 1,
            avatar: row['avatar'] as Uint8List?,
            createdAt: DateTime.parse(row['created_at'] as String),
          ),
          password: row['password'] as String,
        ),
    ];
  }

  Future<void> saveUser(UserAccount account, String password) async {
    final db = _db;
    if (db == null) return;
    await db.insert(
      'local_users',
      {
        'email': account.email,
        'campus_id': account.campusId,
        'role': account.role.name,
        'full_name': account.fullName,
        'email_verified': account.emailVerified ? 1 : 0,
        'match_alerts_enabled': account.matchAlertsEnabled ? 1 : 0,
        'password': password,
        'avatar': account.avatar,
        'created_at': account.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Item>> loadReports() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('local_reports');
    final photoRows = await db.query(
      'local_report_photos',
      orderBy: 'position ASC',
    );
    final photosByReport = <String, List<Uint8List>>{};
    for (final row in photoRows) {
      final id = row['report_id'] as String;
      (photosByReport[id] ??= []).add(row['bytes'] as Uint8List);
    }

    final result = <Item>[];
    for (final row in rows) {
      final id = row['id'] as String;
      final map = jsonDecode(row['payload_json'] as String)
          as Map<String, dynamic>;
      result.add(_itemFromJson(id, map, photosByReport[id] ?? const []));
    }
    return result;
  }

  Future<void> saveReport(Item item) async {
    final db = _db;
    if (db == null) return;
    final payload = jsonEncode(_itemToJson(item));
    final stamp =
        (item.updatedAt ?? item.createdAt ?? DateTime.now()).toIso8601String();
    await db.transaction((txn) async {
      await txn.insert(
        'local_reports',
        {
          'id': item.id,
          'payload_json': payload,
          'updated_at': stamp,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'local_report_photos',
        where: 'report_id = ?',
        whereArgs: [item.id],
      );
      for (var i = 0; i < item.photos.length; i++) {
        await txn.insert('local_report_photos', {
          'report_id': item.id,
          'position': i,
          'bytes': item.photos[i],
        });
      }
    });
  }

  Future<void> replaceAllReports(List<Item> remoteItems) async {
    final db = _db;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete('local_report_photos');
      await txn.delete('local_reports');
      for (final item in remoteItems) {
        final payload = jsonEncode(_itemToJson(item));
        final stamp =
            (item.updatedAt ?? item.createdAt ?? DateTime.now())
                .toIso8601String();
        await txn.insert(
          'local_reports',
          {
            'id': item.id,
            'payload_json': payload,
            'updated_at': stamp,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        for (var i = 0; i < item.photos.length; i++) {
          await txn.insert('local_report_photos', {
            'report_id': item.id,
            'position': i,
            'bytes': item.photos[i],
          });
        }
      }
    });
  }

  Map<String, dynamic> _itemToJson(Item item) => {
    'nameItem': item.nameItem,
    'subtitle': item.subtitle,
    'description': item.description,
    'location': item.location,
    'isFound': item.isFound,
    'category': item.category,
    'category2': item.category2,
    'eventDate': item.eventDate?.toIso8601String(),
    'eventEndDate': item.eventEndDate?.toIso8601String(),
    'assetPath': item.assetPath,
    'color': item.color,
    'brand': item.brand,
    'reporter': item.reporter,
    'iconCategory': item.iconCategory,
    'ownerId': item.ownerId,
    'verificationDetails': item.verificationDetails,
    'latitude': item.latitude,
    'longitude': item.longitude,
    'isLocationApproximate': item.isLocationApproximate,
    'status': item.status.name,
    'keeping': item.keeping?.name,
    'keepingNote': item.keepingNote,
    'photoTakenAt': item.photoTakenAt?.toIso8601String(),
    'photoLat': item.photoLat,
    'photoLng': item.photoLng,
    'hasUnverifiedPhoto': item.hasUnverifiedPhoto,
    'createdAt': item.createdAt?.toIso8601String(),
    'updatedAt': item.updatedAt?.toIso8601String(),
    'expiresAt': item.expiresAt?.toIso8601String(),
    'closedReason': item.closedReason,
    'editHistory': [
      for (final edit in item.editHistory)
        {'at': edit.at.toIso8601String(), 'fields': edit.fields},
    ],
  };

  Item _itemFromJson(
    String id,
    Map<String, dynamic> map,
    List<Uint8List> photos,
  ) {
    DateTime? parseDate(Object? raw) =>
        raw is String ? DateTime.tryParse(raw) : null;

    ReportStatus status = ReportStatus.active;
    final statusName = map['status'] as String?;
    if (statusName != null) {
      for (final entry in ReportStatus.values) {
        if (entry.name == statusName) status = entry;
      }
    }

    ItemKeeping? keeping;
    final keepingName = map['keeping'] as String?;
    if (keepingName != null) {
      for (final entry in ItemKeeping.values) {
        if (entry.name == keepingName) keeping = entry;
      }
    }

    final rawEdits = map['editHistory'] as List<dynamic>? ?? const [];
    final edits = <ReportEdit>[
      for (final entry in rawEdits)
        if (entry is Map<String, dynamic>)
          ReportEdit(
            at: DateTime.parse(entry['at'] as String),
            fields: List<String>.from(entry['fields'] as List<dynamic>),
          ),
    ];

    return Item(
      id: id,
      nameItem: map['nameItem'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      description: map['description'] as String? ?? '',
      location: map['location'] as String? ?? '',
      isFound: map['isFound'] as bool? ?? false,
      category: map['category'] as String? ?? 'Lainnya',
      category2: map['category2'] as String?,
      eventDate: parseDate(map['eventDate']),
      eventEndDate: parseDate(map['eventEndDate']),
      photos: photos,
      assetPath: map['assetPath'] as String?,
      color: map['color'] as String?,
      brand: map['brand'] as String?,
      reporter: map['reporter'] as String?,
      iconCategory: map['iconCategory'] as String?,
      ownerId: map['ownerId'] as String?,
      verificationDetails: List<String>.from(
        map['verificationDetails'] as List<dynamic>? ?? const [],
      ),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      isLocationApproximate: map['isLocationApproximate'] as bool? ?? false,
      status: status,
      keeping: keeping,
      keepingNote: map['keepingNote'] as String?,
      photoTakenAt: parseDate(map['photoTakenAt']),
      photoLat: (map['photoLat'] as num?)?.toDouble(),
      photoLng: (map['photoLng'] as num?)?.toDouble(),
      hasUnverifiedPhoto: map['hasUnverifiedPhoto'] as bool? ?? false,
      createdAt: parseDate(map['createdAt']),
      updatedAt: parseDate(map['updatedAt']),
      expiresAt: parseDate(map['expiresAt']),
      closedReason: map['closedReason'] as String?,
      editHistory: edits,
    );
  }

  Future<List<Claim>> loadClaims() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query('local_claims');
    return [
      for (final row in rows)
        _claimFromJson(
          row['id'] as String,
          jsonDecode(row['payload_json'] as String) as Map<String, dynamic>,
        ),
    ];
  }

  Future<void> saveClaim(Claim claim) async {
    final db = _db;
    if (db == null) return;
    await db.insert(
      'local_claims',
      {
        'id': claim.id,
        'payload_json': jsonEncode({
          'matchId': claim.matchId,
          'foundItemId': claim.foundItemId,
          'claimantId': claim.claimantId,
          'answers': claim.answers,
          'reason': claim.reason,
          'evidence': claim.evidence,
          'createdAt': claim.createdAt.toIso8601String(),
          'status': claim.status.name,
          'claimantConfirmedResolution': claim.claimantConfirmedResolution,
          'ownerConfirmedResolution': claim.ownerConfirmedResolution,
          'decidedAt': claim.decidedAt?.toIso8601String(),
        }),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> replaceAllClaims(List<Claim> remoteClaims) async {
    final db = _db;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete('local_claims');
      for (final claim in remoteClaims) {
        await txn.insert(
          'local_claims',
          {
            'id': claim.id,
            'payload_json': jsonEncode({
              'matchId': claim.matchId,
              'foundItemId': claim.foundItemId,
              'claimantId': claim.claimantId,
              'answers': claim.answers,
              'reason': claim.reason,
              'evidence': claim.evidence,
              'createdAt': claim.createdAt.toIso8601String(),
              'status': claim.status.name,
              'claimantConfirmedResolution':
                  claim.claimantConfirmedResolution,
              'ownerConfirmedResolution': claim.ownerConfirmedResolution,
              'decidedAt': claim.decidedAt?.toIso8601String(),
            }),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Claim _claimFromJson(String id, Map<String, dynamic> map) {
    ClaimStatus status = ClaimStatus.pending;
    final statusName = map['status'] as String?;
    if (statusName != null) {
      for (final entry in ClaimStatus.values) {
        if (entry.name == statusName) status = entry;
      }
    }
    return Claim(
      id: id,
      matchId: map['matchId'] as String,
      foundItemId: map['foundItemId'] as String,
      claimantId: map['claimantId'] as String,
      answers: map['answers'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      evidence: map['evidence'] as String? ?? '',
      createdAt: DateTime.parse(map['createdAt'] as String),
      status: status,
      claimantConfirmedResolution:
          map['claimantConfirmedResolution'] as bool? ?? false,
      ownerConfirmedResolution:
          map['ownerConfirmedResolution'] as bool? ?? false,
      decidedAt: map['decidedAt'] == null
          ? null
          : DateTime.tryParse(map['decidedAt'] as String),
    );
  }

  Future<List<ClaimComment>> loadComments() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query(
      'local_claim_comments',
      orderBy: 'created_at ASC',
    );
    return [
      for (final row in rows)
        ClaimComment(
          id: row['id'] as String,
          claimId: row['claim_id'] as String,
          senderId: row['sender_id'] as String,
          message: row['message'] as String,
          createdAt: DateTime.parse(row['created_at'] as String),
        ),
    ];
  }

  Future<void> saveComment(ClaimComment comment) async {
    final db = _db;
    if (db == null) return;
    await db.insert(
      'local_claim_comments',
      {
        'id': comment.id,
        'claim_id': comment.claimId,
        'sender_id': comment.senderId,
        'message': comment.message,
        'created_at': comment.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> replaceCommentsForClaim(
    String claimId,
    List<ClaimComment> comments,
  ) async {
    final db = _db;
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.delete(
        'local_claim_comments',
        where: 'claim_id = ?',
        whereArgs: [claimId],
      );
      for (final comment in comments) {
        await txn.insert(
          'local_claim_comments',
          {
            'id': comment.id,
            'claim_id': comment.claimId,
            'sender_id': comment.senderId,
            'message': comment.message,
            'created_at': comment.createdAt.toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<Map<String, MatchStatus>> loadMatchStates() async {
    final db = _db;
    if (db == null) return const {};
    final rows = await db.query('local_match_states');
    final states = <String, MatchStatus>{};
    for (final row in rows) {
      final statusName = row['status'] as String;
      for (final entry in MatchStatus.values) {
        if (entry.name == statusName) {
          states[row['match_id'] as String] = entry;
        }
      }
    }
    return states;
  }

  Future<void> saveMatchState(String matchId, MatchStatus status) async {
    final db = _db;
    if (db == null) return;
    await db.insert(
      'local_match_states',
      {'match_id': matchId, 'status': status.name},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<UserAbuseReport>> loadAbuseReports() async {
    final db = _db;
    if (db == null) return const [];
    final rows = await db.query(
      'local_abuse_reports',
      orderBy: 'created_at DESC',
    );
    return [
      for (final row in rows)
        UserAbuseReport(
          id: row['id'] as String,
          claimId: row['claim_id'] as String,
          reportId: row['report_id'] as String,
          reporterId: row['reporter_id'] as String,
          reportedUserId: row['reported_user_id'] as String,
          reason: AbuseReportReason.values.firstWhere(
            (r) => r.name == row['reason'],
            orElse: () => AbuseReportReason.other,
          ),
          note: row['note'] as String,
          createdAt: DateTime.parse(row['created_at'] as String),
        ),
    ];
  }

  Future<void> saveAbuseReport(UserAbuseReport report) async {
    final db = _db;
    if (db == null) return;
    await db.insert(
      'local_abuse_reports',
      {
        'id': report.id,
        'claim_id': report.claimId,
        'report_id': report.reportId,
        'reporter_id': report.reporterId,
        'reported_user_id': report.reportedUserId,
        'reason': report.reason.name,
        'note': report.note,
        'created_at': report.createdAt.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
