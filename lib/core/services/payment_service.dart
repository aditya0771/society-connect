import '../config/env_config.dart';
import '../errors/app_exception.dart';
import 'supabase_service.dart';

class PaymentOrderResult {
  const PaymentOrderResult({
    required this.paymentId,
    required this.gateway,
    required this.orderId,
    required this.amountPaise,
    required this.keyId,
  });

  final String paymentId;
  final String gateway;
  final String orderId;
  final int amountPaise;
  final String keyId;
}

class PaymentService {
  const PaymentService();

  bool get isOnlineGatewayConfigured => EnvConfig.isPaymentGatewayConfigured;

  /// Creates an order via Supabase Edge Function.
  /// Never simulates a successful payment when gateway credentials are missing.
  Future<PaymentOrderResult> createOnlineOrder({
    required String societyId,
    required String billId,
    String gateway = 'razorpay',
  }) async {
    if (!isOnlineGatewayConfigured) {
      throw AppException(
        'Online payment gateway is not configured yet. Please configure Razorpay/Cashfree credentials in Supabase Edge Functions, or pay via Cash/Cheque through the Treasurer.',
        code: 'GATEWAY_NOT_CONFIGURED',
      );
    }

    final response = await SupabaseService.client.functions.invoke(
      'create-payment-order',
      body: {
        'society_id': societyId,
        'bill_id': billId,
        'gateway': gateway,
      },
    );

    final data = response.data;
    if (response.status != 200 || data is! Map<String, dynamic>) {
      final msg = data is Map<String, dynamic>
          ? (data['message'] ?? data['error'] ?? 'Failed to initialize payment')
          : 'Failed to initialize payment';
      throw AppException(
        msg.toString(),
        code: data is Map<dynamic, dynamic> ? data['code']?.toString() : null,
      );
    }

    return PaymentOrderResult(
      paymentId: data['payment_id'] as String,
      gateway: data['gateway'] as String,
      orderId: data['order_id'] as String,
      amountPaise: (data['amount_paise'] as num).toInt(),
      keyId: data['key_id'] as String,
    );
  }
}
