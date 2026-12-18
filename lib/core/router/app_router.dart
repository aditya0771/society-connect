import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/guard/presentation/guard_shell_screen.dart';
import '../../features/owner/presentation/owner_shell_screen.dart';
import '../../features/secretary/presentation/secretary_shell_screen.dart';
import '../../features/super_admin/presentation/super_admin_shell_screen.dart';
import '../../features/tenant/presentation/tenant_shell_screen.dart';
import '../../features/treasurer/presentation/treasurer_shell_screen.dart';
import '../constants/app_constants.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final sessionState = ref.watch(authSessionProvider);

  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      if (sessionState.isLoading) return null;
      final profile = sessionState.valueOrNull;
      final isLogin = state.matchedLocation == '/login';

      if (profile == null) {
        return isLogin ? null : '/login';
      }

      final targetRoute = switch (profile.currentRole) {
        AppRole.superAdmin => '/super-admin',
        AppRole.secretary => '/secretary',
        AppRole.treasurer => '/treasurer',
        AppRole.residentOwner => '/owner',
        AppRole.residentTenant => '/tenant',
        AppRole.securityGuard => '/guard',
        null => '/unassigned',
      };

      if (isLogin || state.matchedLocation == '/') {
        return targetRoute;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/super-admin', builder: (_, __) => const SuperAdminShellScreen()),
      GoRoute(path: '/secretary', builder: (_, __) => const SecretaryShellScreen()),
      GoRoute(path: '/treasurer', builder: (_, __) => const TreasurerShellScreen()),
      GoRoute(path: '/owner', builder: (_, __) => const OwnerShellScreen()),
      GoRoute(path: '/tenant', builder: (_, __) => const TenantShellScreen()),
      GoRoute(path: '/guard', builder: (_, __) => const GuardShellScreen()),
      GoRoute(
        path: '/unassigned',
        builder: (ctx, __) => _UnassignedRoleScreen(ref: ref),
      ),
    ],
  );
});

class _UnassignedRoleScreen extends StatelessWidget {
  const _UnassignedRoleScreen({required this.ref});
  final Ref ref;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SocietyConnect')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_user_outlined, size: 56),
              const SizedBox(height: 12),
              Text(
                'Account Verified — Role Assignment Pending',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'For security, roles are assigned server-side by your Society Secretary or Super Admin.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref.read(authSessionProvider.notifier).refreshProfile(),
                child: const Text('Refresh Role Status'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.read(authSessionProvider.notifier).signOut(),
                child: const Text('Sign Out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
