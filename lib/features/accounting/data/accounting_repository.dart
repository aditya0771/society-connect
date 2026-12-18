import '../../../core/errors/app_exception.dart';
import '../../../core/services/supabase_service.dart';

class AccountingRepository {
  const AccountingRepository();

  Future<Map<String, dynamic>> fetchTreasurerSummary(String societyId) async {
    try {
      final payments = await SupabaseService.client
          .from('payments')
          .select('amount, payment_method, payment_status, payment_date')
          .eq('society_id', societyId);

      final bills = await SupabaseService.client
          .from('maintenance_bills')
          .select('balance_amount, status, due_date')
          .eq('society_id', societyId)
          .neq('status', 'cancelled');

      final expenses = await SupabaseService.client
          .from('expenses')
          .select('amount, status')
          .eq('society_id', societyId)
          .eq('status', 'posted');

      double totalCollection = 0;
      double monthlyCollection = 0;
      double cashBalance = 0;
      double bankBalance = 0;
      double upiTotal = 0;
      double netBankingTotal = 0;
      double chequeTotal = 0;
      int pendingCheques = 0;

      final now = DateTime.now();
      for (final p in payments as List<dynamic>) {
        final amt = (p['amount'] as num).toDouble();
        final method = p['payment_method'] as String;
        final status = p['payment_status'] as String;
        final dt = DateTime.parse(p['payment_date'] as String);

        if (status == 'captured') {
          totalCollection += amt;
          if (dt.year == now.year && dt.month == now.month) {
            monthlyCollection += amt;
          }
          if (method == 'cash') {
            cashBalance += amt;
          } else {
            bankBalance += amt;
          }
          if (method == 'upi') upiTotal += amt;
          if (method == 'net_banking') netBankingTotal += amt;
          if (method == 'cheque') chequeTotal += amt;
        } else if (status == 'pending_verification' && method == 'cheque') {
          pendingCheques++;
        }
      }

      double totalExpenses = 0;
      for (final e in expenses as List<dynamic>) {
        totalExpenses += (e['amount'] as num).toDouble();
      }

      double totalOutstanding = 0;
      double totalOverdue = 0;
      for (final b in bills as List<dynamic>) {
        final bal = (b['balance_amount'] as num).toDouble();
        final st = b['status'] as String;
        final due = DateTime.parse(b['due_date'] as String);
        if (st == 'pending' || st == 'partially_paid' || st == 'overdue') {
          totalOutstanding += bal;
          if (st == 'overdue' || due.isBefore(now)) {
            totalOverdue += bal;
          }
        }
      }

      return {
        'total_collection': totalCollection,
        'monthly_collection': monthlyCollection,
        'total_outstanding': totalOutstanding,
        'total_overdue': totalOverdue,
        'total_expenses': totalExpenses,
        'cash_balance': cashBalance,
        'bank_balance': (bankBalance - totalExpenses).clamp(0, double.infinity),
        'upi_collection': upiTotal,
        'net_banking_collection': netBankingTotal,
        'cheque_collection': chequeTotal,
        'pending_cheques': pendingCheques,
      };
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<List<Map<String, dynamic>>> fetchLedgerAccounts(String societyId) async {
    final res = await SupabaseService.client
        .from('ledger_accounts')
        .select('*')
        .eq('society_id', societyId)
        .order('code');
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<List<Map<String, dynamic>>> fetchJournalEntries(String societyId) async {
    final res = await SupabaseService.client
        .from('journal_entries')
        .select('*, journal_entry_lines(*, ledger_accounts(code, name))')
        .eq('society_id', societyId)
        .order('entry_date', ascending: false);
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<List<Map<String, dynamic>>> fetchExpenses(String societyId) async {
    final res = await SupabaseService.client
        .from('expenses')
        .select('*, vendors(name)')
        .eq('society_id', societyId)
        .order('expense_date', ascending: false);
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<List<Map<String, dynamic>>> fetchIncomeEntries(String societyId) async {
    final res = await SupabaseService.client
        .from('income_entries')
        .select('*')
        .eq('society_id', societyId)
        .order('income_date', ascending: false);
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<void> createExpenseVoucher({
    required String societyId,
    required String category,
    required double amount,
    required String paymentMethod,
    required String description,
    String? vendorId,
    String? paymentReference,
  }) async {
    try {
      final userId = SupabaseService.client.auth.currentUser!.id;
      final voucherNo = 'EXP-${DateTime.now().millisecondsSinceEpoch}';
      await SupabaseService.client.from('expenses').insert({
        'society_id': societyId,
        'voucher_number': voucherNo,
        'category': category,
        'vendor_id': vendorId,
        'payment_method': paymentMethod,
        'payment_reference': paymentReference,
        'amount': amount,
        'description': description,
        'status': 'posted',
        'created_by': userId,
      });
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> createIncomeVoucher({
    required String societyId,
    required String category,
    required double amount,
    required String paymentMethod,
    required String receivedFrom,
    required String description,
    String? paymentReference,
  }) async {
    try {
      final userId = SupabaseService.client.auth.currentUser!.id;
      final voucherNo = 'INC-${DateTime.now().millisecondsSinceEpoch}';
      await SupabaseService.client.from('income_entries').insert({
        'society_id': societyId,
        'voucher_number': voucherNo,
        'category': category,
        'payment_method': paymentMethod,
        'payment_reference': paymentReference,
        'amount': amount,
        'received_from': receivedFrom,
        'description': description,
        'status': 'posted',
        'created_by': userId,
      });
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> reconcilePayment({
    required String paymentId,
    required bool markCaptured,
  }) async {
    try {
      final userId = SupabaseService.client.auth.currentUser!.id;
      await SupabaseService.client.from('payments').update({
        'payment_status': markCaptured ? 'captured' : 'bounced',
        'is_reconciled': true,
        'reconciled_by': userId,
        'reconciled_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', paymentId);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> reverseJournalEntry({
    required String societyId,
    required String journalEntryId,
    required String reason,
  }) async {
    try {
      await SupabaseService.client.rpc(
        'reverse_journal_entry',
        params: {
          'p_society_id': societyId,
          'p_original_entry_id': journalEntryId,
          'p_reason': reason,
        },
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }
}
