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
import '../../community/presentation/community_hub_screen.dart';
import '../../complaints/presentation/complaints_screen.dart';
import '../../documents/presentation/documents_screen.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../secretary/presentation/secretary_shell_screen.dart';
import '../../visitors/presentation/visitors_screen.dart';

class OwnerShellScreen extends ConsumerStatefulWidget {
  const OwnerShellScreen({super.key});

  @override
  ConsumerState<OwnerShellScreen> createState() => _OwnerShellScreenState();
}

class _OwnerShellScreenState extends ConsumerState<OwnerShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final societyId = profile?.activeSocietyId ?? '';

    return FutureBuilder<Map<String, dynamic>?>(
      future: societyId.isEmpty
          ? Future.value(null)
          : SupabaseService.client
              .from('owner_details')
              .select('*, flats(id, flat_number, floor_number, bhk_type, buildings(name), wings(name))')
              .eq('society_id', societyId)
              .eq('user_id', profile!.userId)
              .eq('is_active', true)
              .maybeSingle(),
      builder: (context, ownerSnap) {
        final owner = ownerSnap.data;
        final flat = owner?['flats'] as Map<String, dynamic>?;
        final flatId = flat?['id'] as String?;

        final tabs = [
          _OwnerHomeTab(societyId: societyId, owner: owner, flat: flat),
          _OwnerMaintenanceTab(societyId: societyId, flatId: flatId),
          VisitorsScreen(societyId: societyId, flatId: flatId, isGuardMode: false),
          ComplaintsScreen(societyId: societyId, flatId: flatId, isManager: false),
          _OwnerProfileTab(societyId: societyId, flatId: flatId),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(flat != null ? 'Flat ${flat['flat_number']} • Owner' : 'Owner Portal'),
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

class _OwnerHomeTab extends ConsumerWidget {
  const _OwnerHomeTab({required this.societyId, this.owner, this.flat});
  final String societyId;
  final Map<String, dynamic>? owner;
  final Map<String, dynamic>? flat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final flatId = flat?['id'] as String?;
    final building = flat?['buildings'] as Map<String, dynamic>? ?? {};
    final wing = flat?['wings'] as Map<String, dynamic>? ?? {};

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(child: Text((profile?.fullName ?? 'O')[0].toUpperCase())),
            title: Text(profile?.fullName ?? 'Owner'),
            subtitle: Text(
              flat != null
                  ? 'Flat ${flat!['flat_number']} • ${wing['name'] ?? ''} ${building['name'] ?? ''}'
                  : 'Flat allocation pending',
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (flatId != null)
          FutureBuilder<List<Map<String, dynamic>>>(
            future: ref.read(maintenanceRepoProvider).fetchBills(societyId: societyId, flatId: flatId),
            builder: (_, snap) {
              final bills = snap.data ?? [];
              final due = bills
                  .where((b) => b['status'] != 'cancelled')
                  .fold<double>(0, (s, b) => s + (b['balance_amount'] as num).toDouble());
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.4,
                children: [
                  StatCard(title: 'Outstanding Due', value: Formatters.inr(due), icon: Icons.account_balance_wallet),
                  StatCard(title: 'Total Bills', value: '${bills.length}', icon: Icons.receipt_long),
                ],
              );
            },
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ActionChip(
              avatar: const Icon(Icons.campaign_outlined),
              label: const Text('Announcements & AGM'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => AnnouncementsScreen(societyId: societyId, canManage: false)),
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.folder_outlined),
              label: const Text('Documents'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => DocumentsScreen(societyId: societyId, canUpload: false)),
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.groups_outlined),
              label: const Text('Events, Polls & SOS'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => CommunityHubScreen(societyId: societyId, isAdmin: false, flatId: flatId)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OwnerMaintenanceTab extends ConsumerWidget {
  const _OwnerMaintenanceTab({required this.societyId, required this.flatId});
  final String societyId;
  final String? flatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (flatId == null) {
      return const EmptyStateView(
        icon: Icons.home_work_outlined,
        title: 'No Flat Linked',
        message: 'Contact your Secretary to link your flat.',
      );
    }

    const paymentService = PaymentService();
    const pdfService = PdfReceiptService();

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'Bills'), Tab(text: 'PDF Receipts')]),
          Expanded(
            child: TabBarView(
              children: [
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: ref.read(maintenanceRepoProvider).fetchBills(societyId: societyId, flatId: flatId),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final bills = snap.data ?? [];
                    if (bills.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.receipt_outlined,
                        title: 'No Bills Yet',
                        message: 'Your monthly maintenance bills will appear here.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: bills.length,
                      itemBuilder: (_, i) {
                        final b = bills[i];
                        final bal = (b['balance_amount'] as num).toDouble();
                        return Card(
                          child: ListTile(
                            title: Text('${b['bill_number']} • ${b['billing_month']}'),
                            subtitle: Text('Total: ${Formatters.inr(b['total_amount'] as num)} | Due: ${Formatters.inr(bal)}'),
                            trailing: bal > 0 && b['status'] != 'cancelled'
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
                  future: ref.read(maintenanceRepoProvider).fetchReceipts(societyId: societyId, flatId: flatId),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final receipts = snap.data ?? [];
                    if (receipts.isEmpty) {
                      return const EmptyStateView(
                        icon: Icons.picture_as_pdf_outlined,
                        title: 'No Maintenance Receipts',
                        message: 'Receipts appear automatically once payments are verified.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: receipts.length,
                      itemBuilder: (_, i) {
                        final r = receipts[i];
                        final soc = r['societies'] as Map<String, dynamic>? ?? {};
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.picture_as_pdf),
                            title: Text('${r['receipt_number']} • ${r['billing_month']}'),
                            subtitle: Text('${Formatters.inr(r['payment_amount'] as num)} via ${r['payment_method']}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.share),
                              onPressed: () async {
                                final bytes = await pdfService.buildMaintenanceReceiptPdf(
                                  MaintenanceReceiptPdfData(
                                    societyName: soc['name'] as String? ?? 'Housing Society',
                                    societyAddress: '${soc['address_line1'] ?? ''}, ${soc['city'] ?? ''} ${soc['pincode'] ?? ''}',
                                    registrationNumber: soc['registration_number'] as String? ?? '',
                                    receiptNumber: r['receipt_number'] as String,
                                    memberName: r['member_name'] as String,
                                    flatNumber: r['flat_number'] as String,
                                    billingMonth: r['billing_month'] as String,
                                    paymentDate: DateTime.parse(r['payment_date'] as String),
                                    paymentAmount: (r['payment_amount'] as num).toDouble(),
                                    paymentMethod: r['payment_method'] as String,
                                    transactionReference: r['transaction_reference'] as String? ?? '-',
                                    authorizedSignature: r['authorized_signature_label'] as String? ?? 'Authorized Signatory',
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

class _OwnerProfileTab extends ConsumerStatefulWidget {
  const _OwnerProfileTab({required this.societyId, required this.flatId});
  final String societyId;
  final String? flatId;

  @override
  ConsumerState<_OwnerProfileTab> createState() => _OwnerProfileTabState();
}

class _OwnerProfileTabState extends ConsumerState<_OwnerProfileTab> {
  Future<void> _addFamilyMemberDialog() async {
    if (widget.flatId == null) return;
    final nameCtrl = TextEditingController();
    final relCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool emergency = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Add Family Member'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
              const SizedBox(height: 8),
              TextField(controller: relCtrl, decoration: const InputDecoration(labelText: 'Relationship (e.g. Spouse, Son)')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number')),
              CheckboxListTile(
                value: emergency,
                onChanged: (v) => setModal(() => emergency = v ?? false),
                title: const Text('Emergency Contact'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || relCtrl.text.trim().isEmpty) return;
                final uid = SupabaseService.client.auth.currentUser!.id;
                await SupabaseService.client.from('family_members').insert({
                  'society_id': widget.societyId,
                  'flat_id': widget.flatId,
                  'primary_user_id': uid,
                  'full_name': nameCtrl.text.trim(),
                  'relationship': relCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                  'is_emergency_contact': emergency,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final biometric = ref.read(biometricServiceProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.person),
            title: Text(profile?.fullName ?? ''),
            subtitle: Text('${profile?.email ?? ''} • ${profile?.phone ?? ''}'),
          ),
        ),
        const SizedBox(height: 12),
        if (widget.flatId != null)
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Family Members'),
                  trailing: FilledButton.tonalIcon(
                    onPressed: _addFamilyMemberDialog,
                    icon: const Icon(Icons.person_add),
                    label: const Text('Add'),
                  ),
                ),
                FutureBuilder<List<dynamic>>(
                  future: SupabaseService.client
                      .from('family_members')
                      .select('*')
                      .eq('flat_id', widget.flatId!)
                      .isFilter('deleted_at', null),
                  builder: (_, snap) {
                    final list = snap.data ?? [];
                    if (list.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('No family members added yet.'),
                      );
                    }
                    return Column(
                      children: list.map((f) {
                        return ListTile(
                          title: Text(f['full_name'] as String),
                          subtitle: Text('${f['relationship']} • ${f['phone'] ?? ''}'),
                          trailing: (f['is_emergency_contact'] as bool? ?? false)
                              ? const Chip(label: Text('SOS Contact'))
                              : null,
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.translate),
                title: const Text('Language (English / हिन्दी / मराठी)'),
                trailing: DropdownButton<String>(
                  value: ref.watch(localeProvider).languageCode,
                  items: const [
                    DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
                    DropdownMenuItem(value: 'mr', child: Text('मराठी')),
                  ],
                  onChanged: (code) {
                    if (code != null) ref.read(localeProvider.notifier).state = Locale(code);
                  },
                ),
              ),
              FutureBuilder<bool>(
                future: biometric.isEnabled(),
                builder: (_, snap) => SwitchListTile(
                  secondary: const Icon(Icons.fingerprint),
                  title: const Text('Biometric App Lock'),
                  value: snap.data ?? false,
                  onChanged: (val) async {
                    await biometric.setEnabled(val);
                    setState(() {});
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text('Sign Out'),
                onTap: () => ref.read(authSessionProvider.notifier).signOut(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
