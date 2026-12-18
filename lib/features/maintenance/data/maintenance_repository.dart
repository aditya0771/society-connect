import '../../../core/errors/app_exception.dart';
import '../../../core/services/supabase_service.dart';

class MaintenanceRepository {
  const MaintenanceRepository();

  Future<List<Map<String, dynamic>>> fetchBills({
    required String societyId,
    String? flatId,
    String? status,
  }) async {
    try {
      var query = SupabaseService.client
          .from('maintenance_bills')
          .select('*, flats(flat_number), maintenance_bill_items(*)')
          .eq('society_id', societyId);
      if (flatId != null) query = query.eq('flat_id', flatId);
      if (status != null) query = query.eq('status', status);
      final res = await query.order('billing_month', ascending: false);
      return List<Map<String, dynamic>>.from(res as List<dynamic>);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<int> generateMonthlyBills({
    required String societyId,
    required DateTime billingMonth,
    required DateTime dueDate,
    bool includeParking = true,
  }) async {
    try {
      final res = await SupabaseService.client.rpc(
        'generate_society_maintenance_bills',
        params: {
          'p_society_id': societyId,
          'p_billing_month': billingMonth.toIso8601String().substring(0, 10),
          'p_due_date': dueDate.toIso8601String().substring(0, 10),
          'p_include_parking': includeParking,
        },
      );
      return (res as num).toInt();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> createSingleBill({
    required String societyId,
    required String flatId,
    required String billNumber,
    required DateTime billingMonth,
    required DateTime dueDate,
    required List<Map<String, dynamic>> items,
    double penalty = 0,
    double discount = 0,
    String? notes,
  }) async {
    try {
      final userId = SupabaseService.client.auth.currentUser!.id;
      final subtotal = items.fold<double>(
        0,
        (sum, item) => sum + ((item['amount'] as num).toDouble()),
      );
      final total = (subtotal + penalty - discount).clamp(0, double.infinity).toDouble();
      final normMonth = DateTime(billingMonth.year, billingMonth.month, 1);

      final bill = await SupabaseService.client
          .from('maintenance_bills')
          .insert({
            'society_id': societyId,
            'flat_id': flatId,
            'bill_number': billNumber,
            'billing_month': normMonth.toIso8601String().substring(0, 10),
            'due_date': dueDate.toIso8601String().substring(0, 10),
            'subtotal_amount': subtotal,
            'penalty_amount': penalty,
            'discount_amount': discount,
            'total_amount': total,
            'status': 'pending',
            'notes': notes,
            'created_by': userId,
          })
          .select()
          .single();

      if (items.isNotEmpty) {
        await SupabaseService.client.from('maintenance_bill_items').insert(
              items
                  .map((i) => {
                        'society_id': societyId,
                        'bill_id': bill['id'],
                        'item_name': i['item_name'],
                        'amount': i['amount'],
                      })
                  .toList(),
            );
      }
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> cancelBill({
    required String billId,
    required String reason,
  }) async {
    try {
      final userId = SupabaseService.client.auth.currentUser!.id;
      await SupabaseService.client.from('maintenance_bills').update({
        'status': 'cancelled',
        'cancellation_reason': reason,
        'cancelled_by': userId,
        'cancelled_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', billId);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<String> recordOfflinePayment({
    required String societyId,
    required String billId,
    required double amount,
    required String method,
    String? reference,
    String? chequeNumber,
    DateTime? chequeDate,
    String? bankName,
    String? notes,
  }) async {
    try {
      final receiptId = await SupabaseService.client.rpc(
        'record_offline_maintenance_payment',
        params: {
          'p_society_id': societyId,
          'p_bill_id': billId,
          'p_amount': amount,
          'p_method': method,
          'p_reference': reference,
          'p_cheque_number': chequeNumber,
          'p_cheque_date': chequeDate?.toIso8601String().substring(0, 10),
          'p_bank_name': bankName,
          'p_notes': notes,
        },
      );
      return receiptId.toString();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<List<Map<String, dynamic>>> fetchReceipts({
    required String societyId,
    String? flatId,
  }) async {
    try {
      var q = SupabaseService.client
          .from('receipts')
          .select('*, societies(name, address_line1, city, pincode, registration_number)')
          .eq('society_id', societyId);
      if (flatId != null) q = q.eq('flat_id', flatId);
      final res = await q.order('payment_date', ascending: false);
      return List<Map<String, dynamic>>.from(res as List<dynamic>);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<List<Map<String, dynamic>>> fetchRentReceipts({
    required String societyId,
    String? tenantUserId,
  }) async {
    try {
      var q = SupabaseService.client
          .from('rent_receipts')
          .select('*')
          .eq('society_id', societyId);
      if (tenantUserId != null) q = q.eq('tenant_user_id', tenantUserId);
      final res = await q.order('payment_date', ascending: false);
      return List<Map<String, dynamic>>.from(res as List<dynamic>);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<String> recordRentPaymentAndReceipt({
    required String societyId,
    required String tenancyId,
    required DateTime periodStart,
    required DateTime periodEnd,
    required double rentAmount,
    required DateTime paymentDate,
    required String paymentMethod,
    String? reference,
  }) async {
    try {
      final res = await SupabaseService.client.rpc(
        'record_rent_payment_and_receipt',
        params: {
          'p_society_id': societyId,
          'p_tenancy_id': tenancyId,
          'p_period_start': periodStart.toIso8601String().substring(0, 10),
          'p_period_end': periodEnd.toIso8601String().substring(0, 10),
          'p_rent_amount': rentAmount,
          'p_payment_date': paymentDate.toIso8601String().substring(0, 10),
          'p_method': paymentMethod,
          'p_reference': reference,
        },
      );
      return res.toString();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }
}
