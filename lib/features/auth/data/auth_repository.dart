import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/supabase_service.dart';
import '../domain/user_session.dart';

class AuthRepository {
  const AuthRepository();

  SupabaseClient get _db => SupabaseService.client;

  Session? get currentAuthSession =>
      SupabaseService.isInitialized ? _db.auth.currentSession : null;

  Stream<AuthState> get authStateChanges => _db.auth.onAuthStateChange;

  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      await _db.auth.signInWithPassword(email: email.trim(), password: password);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> signUpWithEmailPassword({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    try {
      await _db.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim(), if (phone != null) 'phone': phone},
        emailRedirectTo: 'io.societyconnect.app://login-callback',
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> signInWithGoogleOAuth() async {
    try {
      await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.societyconnect.app://login-callback',
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> sendPhoneOtp(String phoneE164) async {
    try {
      await _db.auth.signInWithOtp(phone: phoneE164);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> verifyPhoneOtp({
    required String phoneE164,
    required String token,
  }) async {
    try {
      await _db.auth.verifyOTP(
        phone: phoneE164,
        token: token.trim(),
        type: OtpType.sms,
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _db.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: 'io.societyconnect.app://reset-callback',
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> resendVerificationEmail(String email) async {
    try {
      await _db.auth.resend(type: OtpType.signup, email: email.trim());
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> signOut() async {
    try {
      await _db.auth.signOut();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  /// Authoritative server-side role resolution: reads from `public.user_roles`.
  /// Never trusts client-supplied role claims.
  Future<UserSessionProfile?> fetchCurrentProfile() async {
    if (!SupabaseService.isInitialized) return null;
    final authUser = _db.auth.currentUser;
    if (authUser == null) return null;

    final userRow = await _db
        .from('users')
        .select('id, full_name, email, phone, avatar_url, preferred_language, biometric_enabled')
        .eq('id', authUser.id)
        .maybeSingle();

    final roleRows = await _db
        .from('user_roles')
        .select('id, role, society_id, societies(name)')
        .eq('user_id', authUser.id)
        .eq('is_active', true);

    final roles = (roleRows as List<dynamic>)
        .map((e) => UserRoleAssignment.fromJson(e as Map<String, dynamic>))
        .toList();

    return UserSessionProfile(
      userId: authUser.id,
      fullName: (userRow?['full_name'] as String?) ??
          (authUser.email ?? authUser.phone ?? 'Member'),
      email: (userRow?['email'] as String?) ?? authUser.email,
      phone: (userRow?['phone'] as String?) ?? authUser.phone,
      avatarUrl: userRow?['avatar_url'] as String?,
      preferredLanguage: (userRow?['preferred_language'] as String?) ?? 'en',
      biometricEnabled: (userRow?['biometric_enabled'] as bool?) ?? false,
      roles: roles,
      activeRole: roles.isNotEmpty ? roles.first : null,
    );
  }
}
