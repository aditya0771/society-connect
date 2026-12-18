import '../../../core/constants/app_constants.dart';

class UserRoleAssignment {
  const UserRoleAssignment({
    required this.id,
    required this.role,
    this.societyId,
    this.societyName,
  });

  final String id;
  final AppRole role;
  final String? societyId;
  final String? societyName;

  factory UserRoleAssignment.fromJson(Map<String, dynamic> json) {
    final society = json['societies'] as Map<String, dynamic>?;
    return UserRoleAssignment(
      id: json['id'] as String,
      role: AppRole.fromDb(json['role'] as String),
      societyId: json['society_id'] as String?,
      societyName: society?['name'] as String?,
    );
  }
}

class UserSessionProfile {
  const UserSessionProfile({
    required this.userId,
    required this.fullName,
    this.email,
    this.phone,
    this.avatarUrl,
    this.preferredLanguage = 'en',
    this.biometricEnabled = false,
    required this.roles,
    this.activeRole,
  });

  final String userId;
  final String fullName;
  final String? email;
  final String? phone;
  final String? avatarUrl;
  final String preferredLanguage;
  final bool biometricEnabled;
  final List<UserRoleAssignment> roles;
  final UserRoleAssignment? activeRole;

  String? get activeSocietyId => activeRole?.societyId;
  AppRole? get currentRole => activeRole?.role;
  bool get isSuperAdmin => roles.any((r) => r.role == AppRole.superAdmin);

  UserSessionProfile copyWith({
    UserRoleAssignment? activeRole,
    String? preferredLanguage,
    bool? biometricEnabled,
  }) {
    return UserSessionProfile(
      userId: userId,
      fullName: fullName,
      email: email,
      phone: phone,
      avatarUrl: avatarUrl,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      roles: roles,
      activeRole: activeRole ?? this.activeRole,
    );
  }
}
