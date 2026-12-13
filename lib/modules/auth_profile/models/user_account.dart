import 'dart:typed_data';

import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';

class UserAccount {
  const UserAccount({
    required this.email,
    required this.role,
    required this.fullName,
    required this.createdAt,
    this.serverId,
    this.campusId,
    this.emailVerified = false,
    this.matchAlertsEnabled = true,
    this.avatar,
  });

  final String? serverId;

  final String email;

  final String? campusId;
  final AccountRole role;
  final String fullName;
  final bool emailVerified;
  final bool matchAlertsEnabled;
  final DateTime createdAt;

  final Uint8List? avatar;

  String get id => (serverId != null && serverId!.isNotEmpty)
      ? serverId!
      : 'user:$email';

  UserAccount copyWith({
    String? serverId,
    String? fullName,
    bool? emailVerified,
    bool? matchAlertsEnabled,
    Uint8List? avatar,
    bool clearAvatar = false,
  }) {
    return UserAccount(
      serverId: serverId ?? this.serverId,
      email: email,
      campusId: campusId,
      role: role,
      fullName: fullName ?? this.fullName,
      createdAt: createdAt,
      emailVerified: emailVerified ?? this.emailVerified,
      matchAlertsEnabled: matchAlertsEnabled ?? this.matchAlertsEnabled,
      avatar: clearAvatar ? null : (avatar ?? this.avatar),
    );
  }
}

class RegistrationData {
  const RegistrationData({
    required this.fullName,
    required this.campusId,
    required this.email,
    required this.password,
  });

  final String fullName;

  final String campusId;
  final String email;
  final String password;
}
