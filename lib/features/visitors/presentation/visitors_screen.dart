import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/common_widgets.dart';

class VisitorsScreen extends StatefulWidget {
  const VisitorsScreen({
    super.key,
    required this.societyId,
    this.flatId,
    required this.isGuardMode,
  });

  final String societyId;
  final String? flatId;
  final bool isGuardMode;

  @override
  State<VisitorsScreen> createState() => _VisitorsScreenState();
}

class _VisitorsScreenState extends State<VisitorsScreen> {
  String _search = '';

  Future<void> _addVisitorDialog() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final purposeCtrl = TextEditingController(text: 'Personal Visit');
    final vehicleCtrl = TextEditingController();
    String vType = 'guest';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(widget.isGuardMode ? 'Log Walk-in / Delivery / Cab' : 'Pre-Approve Visitor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: vType,
                  items: const [
                    DropdownMenuItem(value: 'guest', child: Text('Guest')),
                    DropdownMenuItem(value: 'delivery', child: Text('Delivery')),
                    DropdownMenuItem(value: 'cab', child: Text('Cab')),
                    DropdownMenuItem(value: 'domestic_help', child: Text('Domestic Help')),
                    DropdownMenuItem(value: 'vendor', child: Text('Vendor')),
                    DropdownMenuItem(value: 'emergency', child: Text('Emergency')),
                  ],
                  onChanged: (v) => setModal(() => vType = v ?? 'guest'),
                  decoration: const InputDecoration(labelText: 'Visitor Category'),
                ),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Visitor Name')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number')),
                const SizedBox(height: 8),
                TextField(controller: purposeCtrl, decoration: const InputDecoration(labelText: 'Purpose')),
                const SizedBox(height: 8),
                TextField(controller: vehicleCtrl, decoration: const InputDecoration(labelText: 'Vehicle Number (Optional)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) return;
                final uid = SupabaseService.client.auth.currentUser!.id;
                await SupabaseService.client.from('visitors').insert({
                  'society_id': widget.societyId,
                  'flat_id': widget.flatId,
                  'requested_by_user_id': widget.isGuardMode ? null : uid,
                  'logged_by_guard_id': widget.isGuardMode ? uid : null,
                  'visitor_name': nameCtrl.text.trim(),
                  'visitor_phone': phoneCtrl.text.trim(),
                  'visitor_type': vType,
                  'purpose': purposeCtrl.text.trim(),
                  'vehicle_number': vehicleCtrl.text.trim().isEmpty ? null : vehicleCtrl.text.trim(),
                  'status': widget.isGuardMode ? (vType == 'emergency' ? 'checked_in' : 'pending') : 'pre_approved',
                  'is_pre_approved': !widget.isGuardMode,
                  if (widget.isGuardMode && vType == 'emergency') 'entry_at': DateTime.now().toUtc().toIso8601String(),
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  void _showQrPass(Map<String, dynamic> visitor) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Visitor Pass • ${visitor['pass_code']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 180,
              height: 180,
              child: QrImageView(data: visitor['qr_token'] as String),
            ),
            const SizedBox(height: 8),
            Text('${visitor['visitor_name']} (${visitor['visitor_type']})'),
            Text('OTP / Code: ${visitor['pass_code']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addVisitorDialog,
        icon: const Icon(Icons.person_add),
        label: Text(widget.isGuardMode ? 'Log Visitor' : 'Pre-Approve'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search by visitor name, phone, or pass code...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _search = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: () {
                var q = SupabaseService.client
                    .from('visitors')
                    .select('*, flats(flat_number)')
                    .eq('society_id', widget.societyId);
                if (widget.flatId != null && !widget.isGuardMode) {
                  q = q.eq('flat_id', widget.flatId!);
                }
                return q.order('created_at', ascending: false);
              }(),
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = (snap.data ?? []).where((v) {
                  final text = '${v['visitor_name']} ${v['visitor_phone']} ${v['pass_code']}'.toLowerCase();
                  return text.contains(_search);
                }).toList();

                if (list.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.badge_outlined,
                    title: 'No Visitors Found',
                    message: 'Pre-approved and gate-logged visitors appear here.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final v = list[i] as Map<String, dynamic>;
                    final status = v['status'] as String;
                    final flat = v['flats'] as Map<String, dynamic>?;
                    return Card(
                      child: ListTile(
                        leading: IconButton(
                          icon: const Icon(Icons.qr_code),
                          onPressed: () => _showQrPass(v),
                        ),
                        title: Text('${v['visitor_name']} • ${v['pass_code']}'),
                        subtitle: Text('${v['visitor_type']} • Flat ${flat?['flat_number'] ?? '-'} • $status'),
                        trailing: widget.isGuardMode
                            ? Wrap(
                                spacing: 4,
                                children: [
                                  if (status == 'pre_approved' || status == 'approved')
                                    FilledButton.tonal(
                                      onPressed: () async {
                                        await SupabaseService.client.from('visitors').update({
                                          'status': 'checked_in',
                                          'entry_at': DateTime.now().toUtc().toIso8601String(),
                                        }).eq('id', v['id'] as String);
                                        setState(() {});
                                      },
                                      child: const Text('Entry'),
                                    ),
                                  if (status == 'checked_in')
                                    OutlinedButton(
                                      onPressed: () async {
                                        await SupabaseService.client.from('visitors').update({
                                          'status': 'checked_out',
                                          'exit_at': DateTime.now().toUtc().toIso8601String(),
                                        }).eq('id', v['id'] as String);
                                        setState(() {});
                                      },
                                      child: const Text('Exit'),
                                    ),
                                ],
                              )
                            : status == 'pending'
                                ? Wrap(
                                    spacing: 4,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.check_circle, color: Colors.green),
                                        onPressed: () async {
                                          await SupabaseService.client.rpc('respond_visitor_approval', params: {
                                            'p_visitor_id': v['id'],
                                            'p_decision': 'approved',
                                          });
                                          setState(() {});
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.cancel, color: Colors.red),
                                        onPressed: () async {
                                          await SupabaseService.client.rpc('respond_visitor_approval', params: {
                                            'p_visitor_id': v['id'],
                                            'p_decision': 'rejected',
                                          });
                                          setState(() {});
                                        },
                                      ),
                                    ],
                                  )
                                : Chip(label: Text(status)),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
