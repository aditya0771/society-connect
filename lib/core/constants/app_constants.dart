enum AppRole {
  residentOwner('resident_owner', 'Resident – Owner'),
  residentTenant('resident_tenant', 'Resident – Tenant'),
  secretary('secretary', 'Secretary'),
  treasurer('treasurer', 'Treasurer'),
  securityGuard('security_guard', 'Security Guard'),
  superAdmin('super_admin', 'Super Admin');

  const AppRole(this.dbValue, this.displayName);

  final String dbValue;
  final String displayName;

  static AppRole fromDb(String value) {
    return AppRole.values.firstWhere(
      (r) => r.dbValue == value,
      orElse: () => AppRole.residentOwner,
    );
  }
}

class AppConstants {
  const AppConstants._();

  static const String appName = 'SocietyConnect';
  static const String currencySymbol = '₹';
  static const String currencyCode = 'INR';
  static const String timezone = 'Asia/Kolkata';
  static const String defaultCountry = 'India';
  static const String superAdminAllowlistEmail = 'naik.aditya531@gmail.com';
  static const double maxSpacing = 24.0;
}
