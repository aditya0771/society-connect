import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/role_switcher_sheet.dart';

class SuperAdminShellScreen extends ConsumerStatefulWidget {
  const SuperAdminShellScreen({super.key});

  @override
  ConsumerState<SuperAdminShellScreen> createState() => _SuperAdminShellScreenState();
}

class _SuperAdminShellScreenState extends ConsumerState<SuperAdminShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;

    const tabs = [
      _SuperAdminDashboardTab(),
      _SuperAdminSocietiesTab(),
      _SuperAdminUsersTab(),
      _SuperAdminAccountsTab(),
      _SuperAdminAuditReportsTab(),
      _SuperAdminSettingsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Super Admin Console'),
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
            onPressed: () => ref.read(authSessionProvider.notifier).signOut(),
          ),
        ],
      ),
      body: tabs[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.apartment_outlined), label: 'Societies'),
          NavigationDestination(icon: Icon(Icons.manage_accounts_outlined), label: 'Users'),
          NavigationDestination(icon: Icon(Icons.account_balance_outlined), label: 'Accounts'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), label: 'Reports'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Settings'),
        ],
      ),
    );
  }
}

class _SuperAdminDashboardTab extends StatelessWidget {
  const _SuperAdminDashboardTab();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        SupabaseService.client.from('societies').select('id'),
        SupabaseService.client.from('users').select('id'),
        SupabaseService.client.from('flats').select('id'),
        SupabaseService.client.from('audit_logs').select('id'),
      ]),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snap.data ?? [[], [], [], []];
        return GridView.count(
          padding: const EdgeInsets.all(16),
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            StatCard(title: 'Total Societies', value: '${(data[0] as List<dynamic>).length}', icon: Icons.apartment),
            StatCard(title: 'Registered Users', value: '${(data[1] as List<dynamic>).length}', icon: Icons.people),
            StatCard(title: 'Total Flats', value: '${(data[2] as List<dynamic>).length}', icon: Icons.home_work),
            StatCard(title: 'Audit Trail Events', value: '${(data[3] as List<dynamic>).length}', icon: Icons.security),
          ],
        );
      },
    );
  }
}

class _SuperAdminSocietiesTab extends StatefulWidget {
  const _SuperAdminSocietiesTab();

  @override
  State<_SuperAdminSocietiesTab> createState() => _SuperAdminSocietiesTabState();
}

class _SuperAdminSocietiesTabState extends State<_SuperAdminSocietiesTab> {
  Future<void> _createSocietyDialog() async {
    final nameCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Pune');
    final pinCtrl = TextEditingController(text: '411001');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Register New Society'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Society Name')),
              const SizedBox(height: 8),
              TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'Registration Number')),
              const SizedBox(height: 8),
              TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Address Line 1')),
              const SizedBox(height: 8),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              const SizedBox(height: 8),
              TextField(controller: pinCtrl, decoration: const InputDecoration(labelText: 'Pincode (6 digits)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              await SupabaseService.client.from('societies').insert({
                'name': nameCtrl.text.trim(),
                'registration_number': regCtrl.text.trim(),
                'address_line1': addrCtrl.text.trim(),
                'city': cityCtrl.text.trim(),
                'pincode': pinCtrl.text.trim(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) setState(() {});
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createSocietyDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Society'),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: SupabaseService.client.from('societies').select('*').order('created_at', ascending: false),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final societies = snap.data ?? [];
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: societies.length,
            itemBuilder: (_, i) {
              final s = societies[i] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.apartment),
                  title: Text(s['name'] as String),
                  subtitle: Text('${s['registration_number']} • ${s['city']} (${s['pincode']})'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SuperAdminUsersTab extends StatelessWidget {
  const _SuperAdminUsersTab();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: SupabaseService.client
          .from('users')
          .select('id, full_name, email, phone, user_roles(role, society_id, is_active)')
          .order('created_at', ascending: false),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final users = snap.data ?? [];
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: users.length,
          itemBuilder: (_, i) {
            final u = users[i] as Map<String, dynamic>;
            final roles = (u['user_roles'] as List<dynamic>? ?? [])
                .map((r) => r['role'].toString())
                .join(', ');
            return Card(
              child: ListTile(
                title: Text(u['full_name'] as String),
                subtitle: Text('${u['email'] ?? u['phone'] ?? ''}\nRoles: ${roles.isEmpty ? 'None' : roles}'),
              ),
            );
          },
        );
      },
    );
  }
}

class _SuperAdminAccountsTab extends StatelessWidget {
  const _SuperAdminAccountsTab();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: SupabaseService.client
          .from('payments')
          .select('payment_number, amount, payment_method, payment_status, payment_date, societies(name)')
          .order('payment_date', ascending: false)
          .limit(50),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final payments = snap.data ?? [];
        if (payments.isEmpty) {
          return const EmptyStateView(
            icon: Icons.payments_outlined,
            title: 'No Transactions Yet',
            message: 'Cross-society payment transactions will appear here.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: payments.length,
          itemBuilder: (_, i) {
            final p = payments[i] as Map<String, dynamic>;
            final soc = p['societies'] as Map<String, dynamic>? ?? {};
            return Card(
              child: ListTile(
                title: Text('${p['payment_number']} • ${soc['name'] ?? ''}'),
                subtitle: Text('${p['payment_method']} • ${p['payment_status']}'),
                trailing: Text(Formatters.inr(p['amount'] as num)),
              ),
            );
          },
        );
      },
    );
  }
}

class _SuperAdminAuditReportsTab extends StatelessWidget {
  const _SuperAdminAuditReportsTab();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: SupabaseService.client
          .from('audit_logs')
          .select('*')
          .order('created_at', ascending: false)
          .limit(100),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final logs = snap.data ?? [];
        if (logs.isEmpty) {
          return const EmptyStateView(
            icon: Icons.history,
            title: 'No Audit Logs',
            message: 'All database mutations are automatically audited.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: logs.length,
          itemBuilder: (_, i) {
            final l = logs[i] as Map<String, dynamic>;
            return Card(
              child: ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: Text('${l['action']} on ${l['table_name']}'),
                subtitle: Text('${l['actor_email'] ?? 'system'} • ${Formatters.dateTimeIst(DateTime.parse(l['created_at'] as String))}'),
              ),
            );
          },
        );
      },
    );
  }
}

class _SuperAdminSettingsTab extends StatelessWidget {
  const _SuperAdminSettingsTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.admin_panel_settings),
            title: Text('Trusted Super Admin Allowlist'),
            subtitle: Text('${AppConstants.superAdminAllowlistEmail} (Server-enforced via admin_allowlist & auth.users trigger)'),
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<dynamic>>(
          future: SupabaseService.client.from('admin_allowlist').select('*'),
          builder: (_, snap) {
            final items = snap.data ?? [];
            return Card(
              child: Column(
                children: items
                    .map((e) => ListTile(
                          leading: const Icon(Icons.verified),
                          title: Text(e['email'] as String),
                          subtitle: Text(e['notes'] as String? ?? 'Active'),
                        ))
                    .toList(),
              ),
            );
          },
        ),
      ],
    );
  }
}
