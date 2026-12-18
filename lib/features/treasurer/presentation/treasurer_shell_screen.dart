import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/excel_service.dart';
import '../../../core/services/pdf_receipt_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../accounting/data/accounting_repository.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../secretary/presentation/secretary_shell_screen.dart';

final accountingRepoProvider = Provider<AccountingRepository>((ref) => const AccountingRepository());

class TreasurerShellScreen extends ConsumerStatefulWidget {
  const TreasurerShellScreen({super.key});

  @override
  ConsumerState<TreasurerShellScreen> createState() => _TreasurerShellScreenState();
}

class _TreasurerShellScreenState extends ConsumerState<TreasurerShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final societyId = profile?.activeSocietyId ?? '';

    final tabs = [
      TreasurerDashboardTab(societyId: societyId),
      TreasurerAccountsTab(societyId: societyId),
      TreasurerCollectionsTab(societyId: societyId),
      TreasurerExpensesTab(societyId: societyId),
      TreasurerReportsTab(societyId: societyId),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(profile?.activeRole?.societyName ?? 'Treasurer Accounting'),
        actions: [
          if ((profile?.roles.length ?? 0) > 1)
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              onPressed: () => showModalBottomSheet(
                context: context,
                builder: (_) => const RoleSwitcherSheet(),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'Sign Out',
                message: 'Are you sure you want to sign out?',
              );
              if (ok) await ref.read(authSessionProvider.notifier).signOut();
            },
          ),
        ],
      ),
      body: societyId.isEmpty
          ? const EmptyStateView(
              icon: Icons.account_balance,
              title: 'No Society Assigned',
              message: 'No Treasurer role assignment found.',
            )
          : tabs[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Accounts'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), label: 'Collections'),
          NavigationDestination(icon: Icon(Icons.receipt_outlined), label: 'Expenses'),
          NavigationDestination(icon: Icon(Icons.summarize_outlined), label: 'Reports'),
        ],
      ),
    );
  }
}

class TreasurerDashboardTab extends ConsumerWidget {
  const TreasurerDashboardTab({super.key, required this.societyId});
  final String societyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<Map<String, dynamic>>(
      future: ref.read(accountingRepoProvider).fetchTreasurerSummary(societyId),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return ErrorStateView(message: snap.error.toString());
        final s = snap.data ?? {};
        final cards = [
          ('Total Collection', Formatters.inr((s['total_collection'] as num?) ?? 0), Icons.account_balance_wallet),
          ('Monthly Collection', Formatters.inr((s['monthly_collection'] as num?) ?? 0), Icons.calendar_month),
          ('Total Outstanding', Formatters.inr((s['total_outstanding'] as num?) ?? 0), Icons.pending_actions),
          ('Total Overdue', Formatters.inr((s['total_overdue'] as num?) ?? 0), Icons.warning_amber),
          ('Total Expenses', Formatters.inr((s['total_expenses'] as num?) ?? 0), Icons.money_off),
          ('Cash Balance', Formatters.inr((s['cash_balance'] as num?) ?? 0), Icons.currency_rupee),
          ('Bank Balance', Formatters.inr((s['bank_balance'] as num?) ?? 0), Icons.account_balance),
          ('UPI Collection', Formatters.inr((s['upi_collection'] as num?) ?? 0), Icons.qr_code_2),
          ('Net Banking', Formatters.inr((s['net_banking_collection'] as num?) ?? 0), Icons.language),
          ('Cheque Collection', Formatters.inr((s['cheque_collection'] as num?) ?? 0), Icons.description_outlined),
          ('Pending Cheques', '${s['pending_cheques'] ?? 0}', Icons.hourglass_bottom),
        ];
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.35,
          ),
          itemCount: cards.length,
          itemBuilder: (_, i) => StatCard(title: cards[i].$1, value: cards[i].$2, icon: cards[i].$3),
        );
      },
    );
  }
}

class TreasurerAccountsTab extends ConsumerStatefulWidget {
  const TreasurerAccountsTab({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<TreasurerAccountsTab> createState() => _TreasurerAccountsTabState();
}

class _TreasurerAccountsTabState extends ConsumerState<TreasurerAccountsTab> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Chart of Accounts'),
              Tab(text: 'Journal & Ledger'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: ref.read(accountingRepoProvider).fetchLedgerAccounts(widget.societyId),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final accounts = snap.data ?? [];
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: accounts.length,
                      itemBuilder: (_, i) {
                        final a = accounts[i];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(child: Text(a['code'].toString())),
                            title: Text(a['name'] as String),
                            subtitle: Text((a['account_type'] as String).toUpperCase()),
                          ),
                        );
                      },
                    );
                  },
                ),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: ref.read(accountingRepoProvider).fetchJournalEntries(widget.societyId),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final entries = snap.data ?? [];
                    if (entries.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.book_outlined,
                        title: 'No Journal Entries',
                        message: 'Double-entry journal lines are posted automatically on collections and vouchers.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: entries.length,
                      itemBuilder: (_, i) {
                        final e = entries[i];
                        final lines = (e['journal_entry_lines'] as List<dynamic>?) ?? [];
                        return Card(
                          child: ExpansionTile(
                            title: Text('${e['entry_number']} • ${e['entry_date']}'),
                            subtitle: Text(e['narration'] as String),
                            children: [
                              ...lines.map((l) {
                                final acct = l['ledger_accounts'] as Map<String, dynamic>? ?? {};
                                return ListTile(
                                  dense: true,
                                  title: Text('${acct['code']} ${acct['name']}'),
                                  trailing: Text(
                                    (l['debit'] as num) > 0
                                        ? 'Dr ${Formatters.inr(l['debit'] as num)}'
                                        : 'Cr ${Formatters.inr(l['credit'] as num)}',
                                  ),
                                );
                              }),
                              if (e['reverses_entry_id'] == null)
                                TextButton.icon(
                                  onPressed: () async {
                                    final ok = await showConfirmDialog(
                                      context,
                                      title: 'Post Reversal Entry',
                                      message: 'Financial records cannot be deleted. Post an offsetting reversal journal entry?',
                                    );
                                    if (!ok) return;
                                    await ref.read(accountingRepoProvider).reverseJournalEntry(
                                          societyId: widget.societyId,
                                          journalEntryId: e['id'] as String,
                                          reason: 'Treasurer adjustment reversal',
                                        );
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.undo),
                                  label: const Text('Create Reversal Entry'),
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TreasurerCollectionsTab extends ConsumerStatefulWidget {
  const TreasurerCollectionsTab({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<TreasurerCollectionsTab> createState() => _TreasurerCollectionsTabState();
}

class _TreasurerCollectionsTabState extends ConsumerState<TreasurerCollectionsTab> {
  Future<void> _recordPaymentDialog(Map<String, dynamic> bill) async {
    final amtCtrl = TextEditingController(text: (bill['balance_amount'] as num).toString());
    final refCtrl = TextEditingController();
    String method = 'cash';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Record Payment (${bill['bill_number']})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: method,
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Cash')),
                  DropdownMenuItem(value: 'cheque', child: Text('Cheque')),
                  DropdownMenuItem(value: 'upi', child: Text('UPI')),
                  DropdownMenuItem(value: 'net_banking', child: Text('Net Banking')),
                ],
                onChanged: (v) => setModalState(() => method = v ?? 'cash'),
                decoration: const InputDecoration(labelText: 'Payment Method'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: refCtrl,
                decoration: InputDecoration(
                  labelText: method == 'cheque' ? 'Cheque Number' : 'Transaction Reference',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amtCtrl.text) ?? 0;
                if (amount <= 0) return;
                await ref.read(maintenanceRepoProvider).recordOfflinePayment(
                      societyId: widget.societyId,
                      billId: bill['id'] as String,
                      amount: amount,
                      method: method,
                      reference: refCtrl.text.trim().isEmpty ? null : refCtrl.text.trim(),
                      chequeNumber: method == 'cheque' ? refCtrl.text.trim() : null,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Post & Issue Receipt'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: ref.read(maintenanceRepoProvider).fetchBills(societyId: widget.societyId),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final bills = (snap.data ?? []).where((b) => (b['balance_amount'] as num) > 0 && b['status'] != 'cancelled').toList();
        if (bills.isEmpty) {
          return const EmptyStateView(
            icon: Icons.check_circle_outline,
            title: 'All Bills Settled',
            message: 'There are no unpaid maintenance bills right now.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: bills.length,
          itemBuilder: (_, i) {
            final b = bills[i];
            final flat = b['flats'] as Map<String, dynamic>? ?? {};
            return Card(
              child: ListTile(
                title: Text('Flat ${flat['flat_number']} • ${b['bill_number']}'),
                subtitle: Text('Due: ${Formatters.inr(b['balance_amount'] as num)}'),
                trailing: FilledButton(
                  onPressed: () => _recordPaymentDialog(b),
                  child: const Text('Collect'),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class TreasurerExpensesTab extends ConsumerStatefulWidget {
  const TreasurerExpensesTab({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<TreasurerExpensesTab> createState() => _TreasurerExpensesTabState();
}

class _TreasurerExpensesTabState extends ConsumerState<TreasurerExpensesTab> {
  Future<void> _addExpenseDialog() async {
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'electricity';
    String method = 'bank_transfer';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('New Expense Voucher'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: category,
                items: const [
                  DropdownMenuItem(value: 'electricity', child: Text('Electricity')),
                  DropdownMenuItem(value: 'water', child: Text('Water')),
                  DropdownMenuItem(value: 'security', child: Text('Security')),
                  DropdownMenuItem(value: 'housekeeping', child: Text('Housekeeping')),
                  DropdownMenuItem(value: 'repairs', child: Text('Repairs')),
                  DropdownMenuItem(value: 'lift_maintenance', child: Text('Lift Maintenance')),
                  DropdownMenuItem(value: 'staff_salary', child: Text('Staff Salary')),
                  DropdownMenuItem(value: 'vendor_payment', child: Text('Vendor Payment')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => setModal(() => category = v ?? 'electricity'),
                decoration: const InputDecoration(labelText: 'Expense Category'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(labelText: 'Description / Narration'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text) ?? 0;
                if (amt <= 0 || descCtrl.text.trim().isEmpty) return;
                await ref.read(accountingRepoProvider).createExpenseVoucher(
                      societyId: widget.societyId,
                      category: category,
                      amount: amt,
                      paymentMethod: method,
                      description: descCtrl.text.trim(),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Post Voucher'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpenseDialog,
        icon: const Icon(Icons.add),
        label: const Text('Expense Voucher'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: ref.read(accountingRepoProvider).fetchExpenses(widget.societyId),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.receipt_outlined,
              title: 'No Expense Vouchers',
              message: 'Tap + Expense Voucher to record society expenses.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final e = items[i];
              return Card(
                child: ListTile(
                  title: Text('${e['voucher_number']} • ${e['category']}'),
                  subtitle: Text('${e['expense_date']} — ${e['description']}'),
                  trailing: Text(
                    Formatters.inr(e['amount'] as num),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class TreasurerReportsTab extends ConsumerWidget {
  const TreasurerReportsTab({super.key, required this.societyId});
  final String societyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const excel = ExcelService();
    const pdf = PdfReceiptService();

    Future<void> exportExpenses({required bool asPdf}) async {
      final expenses = await ref.read(accountingRepoProvider).fetchExpenses(societyId);
      final headers = ['Voucher', 'Date', 'Category', 'Method', 'Amount (INR)', 'Description'];
      final rows = expenses
          .map((e) => [
                e['voucher_number'].toString(),
                e['expense_date'].toString(),
                e['category'].toString(),
                e['payment_method'].toString(),
                (e['amount'] as num).toStringAsFixed(2),
                e['description'].toString(),
              ])
          .toList();

      if (asPdf) {
        final bytes = await pdf.buildFinancialReportPdf(
          title: 'Expense & Cashbook Report',
          societyName: 'SocietyConnect Ledger',
          headers: headers,
          rows: rows,
        );
        await pdf.saveAndSharePdf(bytes, 'society_expenses_report.pdf');
      } else {
        final bytes = excel.buildReportExcel(sheetName: 'Expenses', headers: headers, rows: rows);
        await excel.saveAndShareBytes(bytes, 'society_expenses_report.xlsx');
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: const Text('Export Financial Statement (PDF)'),
            subtitle: const Text('Income, Expenses, Cashbook & Bankbook summary'),
            onTap: () => exportExpenses(asPdf: true),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: ListTile(
            leading: const Icon(Icons.table_view),
            title: const Text('Export Accounting Ledger (Excel .xlsx)'),
            subtitle: const Text('Download structured spreadsheet for audit & tax filing'),
            onTap: () => exportExpenses(asPdf: false),
          ),
        ),
      ],
    );
  }
}
