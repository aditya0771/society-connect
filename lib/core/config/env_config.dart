/// Runtime environment configuration supplied via `--dart-define`.
/// Never hardcode credentials, service-role keys, or secrets in Dart source.
class EnvConfig {
  const EnvConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String paymentGateway = String.fromEnvironment(
    'PAYMENT_GATEWAY',
    defaultValue: 'unconfigured',
  );

  static const bool enableFcm = bool.fromEnvironment(
    'ENABLE_FCM',
    defaultValue: false,
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get isPaymentGatewayConfigured =>
      paymentGateway == 'razorpay' || paymentGateway == 'cashfree';
}
