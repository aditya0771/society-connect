import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/services/supabase_service.dart';
import '../data/auth_repository.dart';
import '../domain/user_session.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => const AuthRepository());
final biometricServiceProvider = Provider<BiometricService>((ref) => BiometricService());

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);
final localeProvider = StateProvider<Locale>((ref) => const Locale('en'));

final authSessionProvider = StateNotifierProvider<AuthSessionNotifier, AsyncValue<UserSessionProfile?>>(
  (ref) => AuthSessionNotifier(ref.read(authRepositoryProvider), ref),
);

class AuthSessionNotifier extends StateNotifier<AsyncValue<UserSessionProfile?>> {
  AuthSessionNotifier(this._repo, this._ref) : super(const AsyncValue.loading()) {
    _init();
  }

  final AuthRepository _repo;
  final Ref _ref;

  Future<void> _init() async {
    await refreshProfile();
    if (SupabaseService.isInitialized) {
      _repo.authStateChanges.listen((_) {
        refreshProfile();
      });
    }
  }

  Future<void> refreshProfile() async {
    try {
      final profile = await _repo.fetchCurrentProfile();
      if (profile != null) {
        _ref.read(localeProvider.notifier).state = Locale(profile.preferredLanguage);
      }
      state = AsyncValue.data(profile);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  void switchRole(UserRoleAssignment role) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncValue.data(current.copyWith(activeRole: role));
  }

  Future<void> signOut() async {
    await _repo.signOut();
    state = const AsyncValue.data(null);
  }
}
