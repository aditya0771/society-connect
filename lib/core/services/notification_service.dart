import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../config/env_config.dart';
import 'supabase_service.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  bool _fcmReady = false;

  bool get isFcmReady => _fcmReady;

  Future<void> initialize() async {
    if (!EnvConfig.enableFcm) return;
    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token != null && SupabaseService.isInitialized) {
        await _registerFcmToken(token);
      }
      messaging.onTokenRefresh.listen(_registerFcmToken);
      _fcmReady = true;
    } catch (_) {
      _fcmReady = false;
    }
  }

  Future<void> _registerFcmToken(String token) async {
    if (!SupabaseService.isInitialized) return;
    final user = SupabaseService.client.auth.currentUser;
    if (user == null) return;
    final row = await SupabaseService.client
        .from('users')
        .select('fcm_tokens')
        .eq('id', user.id)
        .maybeSingle();
    final existing = List<String>.from((row?['fcm_tokens'] as List<dynamic>?) ?? const []);
    if (!existing.contains(token)) {
      existing.add(token);
      await SupabaseService.client
          .from('users')
          .update({'fcm_tokens': existing})
          .eq('id', user.id);
    }
  }
}
