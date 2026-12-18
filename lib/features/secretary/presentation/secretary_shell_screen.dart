import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../announcements/presentation/announcements_screen.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../community/presentation/community_hub_screen.dart';
import '../../complaints/presentation/complaints_screen.dart';
import '../../documents/presentation/documents_screen.dart';
import '../../maintenance/data/maintenance_repository.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../parking/presentation/parking_screen.dart';
import '../../visitors/presentation/visitors_screen.dart';
import '../data/secretary_repository.dart';
import 'secretary_bulk_import_screen.dart';

final secretaryRepoProvider = Provider<SecretaryRepository>((ref) => const SecretaryRepository());
final maintenanceRepoProvider = Provider<MaintenanceRepository>((ref) => const MaintenanceRepository());

class SecretaryShellScreen extends ConsumerStatefulWidget {
  const SecretaryShellScreen({super.key});

  @override
  ConsumerState<SecretaryShellScreen> createState() => _SecretaryShellScreenState();
}

class _SecretaryShellScreenState extends ConsumerState<SecretaryShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final societyId = profile?.activeSocietyId ?? '';

    final tabs = [
      SecretaryDashboardTab(societyId: societyId, onNavigateTab: (i) => setState(() => _index = i)),
      SecretaryMembersTab(societyId: societyId),
      SecretaryMaintenanceTab(societyId: societyId),
      VisitorsScreen(societyId: societyId, isGuardMode: false),
      SecretaryMoreTab(societyId: societyId),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(profile?.activeRole?.societyName ?? 'Secretary Console'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => NotificationsScreen(societyId: societyId)),
            ),
          ),
          if ((profile?.roles.length ?? 0) > 1)
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Switch Role',
              onPressed: () => showModalBottomSheet(
                context: context,
                builder: (_) => const RoleSwitcherSheet(),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sign Out',
            onPressed: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'Sign Out',
                message: 'Are you sure you want to sign out of SocietyConnect?',
              );
              if (ok) await ref.read(authSessionProvider.notifier).signOut();
            },
          ),
        ],
      ),
      body: societyId.isEmpty
          ? const EmptyStateView(
              icon: Icons.apartment,
              title: 'No Society Assigned',
              message: 'Ask a Super Admin to assign your Secretary role to a society.',
            )
          : tabs[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.group_outlined), label: 'Members'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Maintenance'),
          NavigationDestination(icon: Icon(Icons.badge_outlined), label: 'Visitors'),
          NavigationDestination(icon: Icon(Icons.apps_outlined), label: 'More'),
        ],
      ),
    );
  }
}

class SecretaryDashboardTab extends ConsumerWidget {
  const SecretaryDashboardTab({
    super.key,
    required this.societyId,
    required this.onNavigateTab,
  });

  final String societyId;
  final ValueChanged<int> onNavigateTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<Map<String, dynamic>>(
      future: ref.read(secretaryRepoProvider).fetchDashboardStats(societyId),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorStateView(message: snap.error.toString());
        }
        final s = snap.data ?? {};
        final metrics = [
          ('Total Flats', '${s['total_flats'] ?? 0}', Icons.apartment),
          ('Occupied Flats', '${s['occupied_flats'] ?? 0}', Icons.home),
          ('Vacant Flats', '${s['vacant_flats'] ?? 0}', Icons.home_outlined),
          ('Owners', '${s['total_owners'] ?? 0}', Icons.person),
          ('Tenants', '${s['total_tenants'] ?? 0}', Icons.people),
          ('Family Members', '${s['total_family_members'] ?? 0}', Icons.family_restroom),
          ('Parking Spaces', '${s['total_parking_spaces'] ?? 0}', Icons.local_parking),
          ('Security Guards', '${s['total_security_guards'] ?? 0}', Icons.security),
          ('Monthly Billing', Formatters.inr((s['total_monthly_maintenance'] as num?) ?? 0), Icons.receipt),
          ('Collected', Formatters.inr((s['maintenance_collected'] as num?) ?? 0), Icons.check_circle_outline),
          ('Pending Dues', Formatters.inr((s['maintenance_pending'] as num?) ?? 0), Icons.pending_actions),
          ('Overdue Dues', Formatters.inr((s['maintenance_overdue'] as num?) ?? 0), Icons.warning_amber),
          ('Total Expenses', Formatters.inr((s['total_expenses'] as num?) ?? 0), Icons.payments_outlined),
          ('Open Complaints', '${s['total_complaints'] ?? 0}', Icons.report_problem_outlined),
          ('Upcoming Events', '${s['upcoming_events'] ?? 0}', Icons.event_outlined),
        ];

        return RefreshIndicator(
          onRefresh: () async {},
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.35,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) {
                      final m = metrics[i];
                      return StatCard(title: m.$1, value: m.$2, icon: m.$3);
                    },
                    childCount: metrics.length,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => SecretaryBulkImportScreen(societyId: societyId)),
                        ),
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Bulk Excel/CSV Import'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onNavigateTab(2),
                        icon: const Icon(Icons.receipt_long),
                        label: const Text('Generate Maintenance'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class SecretaryMembersTab extends ConsumerStatefulWidget {
  const SecretaryMembersTab({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<SecretaryMembersTab> createState() => _SecretaryMembersTabState();
}

class _SecretaryMembersTabState extends ConsumerState<SecretaryMembersTab> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search members by name, phone, or role...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _search = v.toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Bulk Excel/CSV Import',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SecretaryBulkImportScreen(societyId: widget.societyId)),
                ),
                icon: const Icon(Icons.upload_file),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: ref.read(secretaryRepoProvider).fetchSocietyMembers(widget.societyId),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) return ErrorStateView(message: snap.error.toString());
              final rows = (snap.data ?? []).where((r) {
                final u = r['users'] as Map<String, dynamic>? ?? {};
                final text = '${u['full_name']} ${u['phone']} ${r['role']}'.toLowerCase();
                return text.contains(_search);
              }).toList();

              if (rows.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.people_outline,
                  title: 'No Members Found',
                  message: 'Add members or import via Excel/CSV.',
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final row = rows[i];
                  final u = row['users'] as Map<String, dynamic>? ?? {};
                  final isActive = row['is_active'] as bool? ?? true;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text((u['full_name'] as String? ?? 'U')[0].toUpperCase())),
                      title: Text(u['full_name'] as String? ?? 'Member'),
                      subtitle: Text('${row['role']} • ${u['phone'] ?? u['email'] ?? ''}'),
                      trailing: Switch(
                        value: isActive,
                        onChanged: (val) async {
                          await ref.read(secretaryRepoProvider).toggleUserRoleActive(
                                userRoleId: row['id'] as String,
                                isActive: val,
                              );
                          setState(() {});
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class SecretaryMaintenanceTab extends ConsumerStatefulWidget {
  const SecretaryMaintenanceTab({super.key, required this.societyId});
  final String societyId;

  @override
  ConsumerState<SecretaryMaintenanceTab> createState() => _SecretaryMaintenanceTabState();
}

class _SecretaryMaintenanceTabState extends ConsumerState<SecretaryMaintenanceTab> {
  Future<void> _generateMonthlyBills() async {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month, 1);
    final due = DateTime(now.year, now.month, 10);
    final ok = await showConfirmDialog(
      context,
      title: 'Generate Monthly Bills',
      message: 'Generate recurring maintenance bills for ${Formatters.monthYear(month)} across all active flats?',
    );
    if (!ok) return;
    try {
      final count = await ref.read(maintenanceRepoProvider).generateMonthlyBills(
            societyId: widget.societyId,
            billingMonth: month,
            dueDate: due,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Generated $count maintenance bills.')),
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _generateMonthlyBills,
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('Bulk Generate Monthly Bills'),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: ref.read(maintenanceRepoProvider).fetchBills(societyId: widget.societyId),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) return ErrorStateView(message: snap.error.toString());
              final bills = snap.data ?? [];
              if (bills.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.receipt_long_outlined,
                  title: 'No Maintenance Bills',
                  message: 'Tap Bulk Generate Monthly Bills to bill all active flats.',
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: bills.length,
                itemBuilder: (ctx, i) {
                  final b = bills[i];
                  final flat = b['flats'] as Map<String, dynamic>? ?? {};
                  final status = b['status'] as String;
                  return Card(
                    child: ListTile(
                      title: Text('Flat ${flat['flat_number'] ?? '-'} • ${b['bill_number']}'),
                      subtitle: Text(
                        'Total: ${Formatters.inr((b['total_amount'] as num?) ?? 0)} | Balance: ${Formatters.inr((b['balance_amount'] as num?) ?? 0)}',
                      ),
                      trailing: Chip(label: Text(status.toUpperCase())),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class SecretaryMoreTab extends StatelessWidget {
  const SecretaryMoreTab({super.key, required this.societyId});
  final String societyId;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Bulk Excel / CSV Import', Icons.upload_file, () => SecretaryBulkImportScreen(societyId: societyId)),
      ('Announcements & Notices', Icons.campaign_outlined, () => AnnouncementsScreen(societyId: societyId, canManage: true)),
      ('Complaints & Tickets', Icons.report_problem_outlined, () => ComplaintsScreen(societyId: societyId, isManager: true)),
      ('Parking Management', Icons.local_parking, () => ParkingScreen(societyId: societyId, canManage: true)),
      ('Society Documents', Icons.folder_copy_outlined, () => DocumentsScreen(societyId: societyId, canUpload: true)),
      ('Events, Polls, Tankers & SOS', Icons.groups_outlined, () => CommunityHubScreen(societyId: societyId, isAdmin: true)),
    ];

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) => Card(
        child: ListTile(
          leading: Icon(items[i].$2),
          title: Text(items[i].$1),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => items[i].$3())),
        ),
      ),
    );
  }
}
