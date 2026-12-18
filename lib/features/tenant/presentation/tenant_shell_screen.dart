import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/payment_service.dart';
import '../../../core/services/pdf_receipt_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../announcements/presentation/announcements_screen.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../complaints/presentation/complaints_screen.dart';
import '../../documents/presentation/documents_screen.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../secretary/presentation/secretary_shell_screen.dart';
import '../../visitors/presentation/visitors_screen.dart';

class TenantShellScreen extends ConsumerStatefulWidget {
  const TenantShellScreen({super.key});

  @override
  ConsumerState<TenantShellScreen> createState() => _TenantShellScreenState();
}

class _TenantShellScreenState extends ConsumerState<TenantShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final societyId = profile?.activeSocietyId ?? '';

    return FutureBuilder<Map<String, dynamic>?>(
      future: societyId.isEmpty
          ? Future.value(null)
          : SupabaseService.client
              .from('tenancy_records')
              .select('*, flats(id, flat_number), tenant_details!inner(user_id), owner_details(hide_phone_from_tenant, users(full_name, phone))')
              .eq('society_id', societyId)
              .eq('tenant_details.user_id', profile!.userId)
              .eq('status', 'active')
              .maybeSingle(),
      builder: (context, snap) {
        final tenancy = snap.data;
        final flat = tenancy?['flats'] as Map<String, dynamic>?;
        final flatId = flat?['id'] as String?;
        final canPayMaint = tenancy?['can_pay_maintenance'] as bool? ?? false;

        final tabs = [
          _TenantHomeTab(societyId: societyId, tenancy: tenancy),
          _TenantMaintenanceAndRentTab(
            societyId: societyId,
            flatId: flatId,
            userId: profile?.userId ?? '',
            canPayMaintenance: canPayMaint,
          ),
          VisitorsScreen(societyId: societyId, flatId: flatId, isGuardMode: false),
          ComplaintsScreen(societyId: societyId, flatId: flatId, isManager: false),
          _TenantProfileTab(tenancy: tenancy),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(flat != null ? 'Flat ${flat['flat_number']} • Tenant' : 'Tenant Portal'),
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
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    builder: (_) => const RoleSwitcherSheet(),
                  ),
                ),
            ],
          ),
          body: tabs[_index],
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Maintenance'),
              NavigationDestination(icon: Icon(Icons.badge_outlined), label: 'Visitors'),
              NavigationDestination(icon: Icon(Icons.report_problem_outlined), label: 'Complaints'),
              NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
            ],
          ),
        );
      },
    );
  }
}

class _TenantHomeTab extends ConsumerWidget {
  const _TenantHomeTab({required this.societyId, required this.tenancy});
  final String societyId;
  final Map<String, dynamic>? tenancy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final flat = tenancy?['flats'] as Map<String, dynamic>?;
    final owner = tenancy?['owner_details'] as Map<String, dynamic>?;
    final ownerUser = owner?['users'] as Map<String, dynamic>?;
    final hidePhone = owner?['hide_phone_from_tenant'] as bool? ?? false;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile?.fullName ?? 'Tenant', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                Text('Flat: ${flat?['flat_number'] ?? 'Unassigned'}'),
                Text('Tenancy: ${tenancy?['lease_start_date'] ?? '-'} to ${tenancy?['lease_end_date'] ?? 'Ongoing'}'),
                if (ownerUser != null)
                  Text(
                    'Owner: ${ownerUser['full_name']}${hidePhone ? ' (Phone private)' : ' (${ownerUser['phone'] ?? ''})'}',
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ActionChip(
              avatar: const Icon(Icons.campaign_outlined),
              label: const Text('Announcements'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => AnnouncementsScreen(societyId: societyId, canManage: false)),
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.folder_outlined),
              label: const Text('Permitted Documents'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => DocumentsScreen(societyId: societyId, canUpload: false)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TenantMaintenanceAndRentTab extends ConsumerWidget {
  const _TenantMaintenanceAndRentTab({
    required this.societyId,
    required this.flatId,
    required this.userId,
    required this.canPayMaintenance,
  });

  final String societyId;
  final String? flatId;
  final String userId;
  final bool canPayMaintenance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const pdfService = PdfReceiptService();
    const paymentService = PaymentService();

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Maintenance Status'),
              Tab(text: 'Rent Receipts (Separate)'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                if (flatId == null)
                  const EmptyStateView(
                    icon: Icons.apartment,
                    title: 'No Active Tenancy',
                    message: 'Tenancy must be active to view flat maintenance.',
                  )
                else
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: ref.read(maintenanceRepoProvider).fetchBills(societyId: societyId, flatId: flatId),
                    builder: (ctx, snap) {
                      if (snap.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final bills = snap.data ?? [];
                      return ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: bills.length,
                        itemBuilder: (_, i) {
                          final b = bills[i];
                          final bal = (b['balance_amount'] as num).toDouble();
                          return Card(
                            child: ListTile(
                              title: Text('${b['bill_number']} • ${b['billing_month']}'),
                              subtitle: Text('Balance: ${Formatters.inr(bal)}'),
                              trailing: canPayMaintenance && bal > 0
                                  ? FilledButton(
                                      onPressed: () async {
                                        try {
                                          await paymentService.createOnlineOrder(
                                            societyId: societyId,
                                            billId: b['id'] as String,
                                          );
                                        } catch (e) {
                                          if (ctx.mounted) {
                                            ScaffoldMessenger.of(ctx).showSnackBar(
                                              SnackBar(content: Text(e.toString())),
                                            );
                                          }
                                        }
                                      },
                                      child: const Text('Pay'),
                                    )
                                  : Chip(label: Text((b['status'] as String).toUpperCase())),
                            ),
                          );
                        },
                      );
                    },
                  ),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: ref.read(maintenanceRepoProvider).fetchRentReceipts(
                        societyId: societyId,
                        tenantUserId: userId,
                      ),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final receipts = snap.data ?? [];
                    if (receipts.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.home_work_outlined,
                        title: 'No Rent Receipts',
                        message: 'Rent receipts are generated strictly from verified rent records, separate from maintenance.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: receipts.length,
                      itemBuilder: (_, i) {
                        final r = receipts[i];
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.picture_as_pdf),
                            title: Text('${r['receipt_number']} • ${r['rent_period']}'),
                            subtitle: Text('Rent: ${Formatters.inr(r['rent_amount'] as num)} • Landlord: ${r['landlord_name']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.download),
                              onPressed: () async {
                                final bytes = await pdfService.buildRentReceiptPdf(
                                  RentReceiptPdfData(
                                    landlordName: r['landlord_name'] as String,
                                    tenantName: r['tenant_name'] as String,
                                    propertyAddress: r['property_address'] as String,
                                    flatNumber: r['flat_number'] as String,
                                    rentPeriod: r['rent_period'] as String,
                                    rentAmount: (r['rent_amount'] as num).toDouble(),
                                    paymentDate: DateTime.parse(r['payment_date'] as String),
                                    paymentMethod: r['payment_method'] as String,
                                    receiptNumber: r['receipt_number'] as String,
                                  ),
                                );
                                await pdfService.saveAndSharePdf(bytes, '${r['receipt_number']}.pdf');
                              },
                            ),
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

class _TenantProfileTab extends ConsumerWidget {
  const _TenantProfileTab({required this.tenancy});
  final Map<String, dynamic>? tenancy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.person),
            title: Text(profile?.fullName ?? 'Tenant'),
            subtitle: Text('${profile?.email ?? ''} • ${profile?.phone ?? ''}'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Sign Out'),
            onTap: () => ref.read(authSessionProvider.notifier).signOut(),
          ),
        ),
      ],
    );
  }
}
