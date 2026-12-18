import 'package:flutter_test/flutter_test.dart';
import 'package:society_connect/core/constants/app_constants.dart';
import 'package:society_connect/features/auth/domain/user_session.dart';

void main() {
  group('Server-resolved Role Session Routing Model', () {
    test('maps all 6 database roles accurately', () {
      expect(AppRole.fromDb('resident_owner'), AppRole.residentOwner);
      expect(AppRole.fromDb('resident_tenant'), AppRole.residentTenant);
      expect(AppRole.fromDb('secretary'), AppRole.secretary);
      expect(AppRole.fromDb('treasurer'), AppRole.treasurer);
      expect(AppRole.fromDb('security_guard'), AppRole.securityGuard);
      expect(AppRole.fromDb('super_admin'), AppRole.superAdmin);
    });

    test('super_admin allowlist constant matches required email', () {
      expect(AppConstants.superAdminAllowlistEmail, 'naik.aditya531@gmail.com');
    });

    test('multi-role user can switch authorized active role', () {
      const ownerRole = UserRoleAssignment(
        id: 'r1',
        role: AppRole.residentOwner,
        societyId: 's1',
        societyName: 'Sahyadri Heights',
      );
      const secRole = UserRoleAssignment(
        id: 'r2',
        role: AppRole.secretary,
        societyId: 's1',
        societyName: 'Sahyadri Heights',
      );

      const session = UserSessionProfile(
        userId: 'u1',
        fullName: 'Test Member',
        roles: [ownerRole, secRole],
        activeRole: ownerRole,
      );

      expect(session.currentRole, AppRole.residentOwner);
      final switched = session.copyWith(activeRole: secRole);
      expect(switched.currentRole, AppRole.secretary);
    });
  });
}
