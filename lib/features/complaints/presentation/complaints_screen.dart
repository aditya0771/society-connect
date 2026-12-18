import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/widgets/common_widgets.dart';

class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({
    super.key,
    required this.societyId,
    this.flatId,
    required this.isManager,
  });

  final String societyId;
  final String? flatId;
  final bool isManager;

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  static const List<String> _categories = [
    'plumbing', 'electricity', 'lift', 'security', 'housekeeping',
    'parking', 'water', 'noise', 'repairs', 'other',
  ];

  static const List<String> _statuses = [
    'submitted', 'acknowledged', 'assigned', 'in_progress', 'resolved', 'closed', 'reopened',
  ];

  Future<void> _raiseComplaintDialog() async {
    if (widget.flatId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link a flat to submit a complaint.')),
      );
      return;
    }
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'plumbing';
    String priority = 'medium';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Submit Complaint'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: category,
                  items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c.toUpperCase()))).toList(),
                  onChanged: (v) => setModal(() => category = v ?? 'plumbing'),
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: priority,
                  items: const ['low', 'medium', 'high', 'critical']
                      .map((p) => DropdownMenuItem(value: p, child: Text(p.toUpperCase())))
                      .toList(),
                  onChanged: (v) => setModal(() => priority = v ?? 'medium'),
                  decoration: const InputDecoration(labelText: 'Priority'),
                ),
                const SizedBox(height: 8),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Subject')),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) return;
                final uid = SupabaseService.client.auth.currentUser!.id;
                await SupabaseService.client.from('complaints').insert({
                  'society_id': widget.societyId,
                  'flat_id': widget.flatId,
                  'raised_by_user_id': uid,
                  'complaint_number': 'CMP-${DateTime.now().millisecondsSinceEpoch}',
                  'category': category,
                  'priority': priority,
                  'title': titleCtrl.text.trim(),
                  'description': descCtrl.text.trim(),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: widget.isManager
          ? null
          : FloatingActionButton.extended(
              onPressed: _raiseComplaintDialog,
              icon: const Icon(Icons.add_comment),
              label: const Text('Raise Complaint'),
            ),
      body: FutureBuilder<List<dynamic>>(
        future: () {
          var q = SupabaseService.client
              .from('complaints')
              .select('*, flats(flat_number)')
              .eq('society_id', widget.societyId);
          if (!widget.isManager && widget.flatId != null) {
            q = q.eq('flat_id', widget.flatId!);
          }
          return q.order('created_at', ascending: false);
        }(),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return const EmptyStateView(
              icon: Icons.check_circle_outline,
              title: 'No Complaints',
              message: 'No open or past complaints found.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            itemBuilder: (_, i) {
              final c = list[i] as Map<String, dynamic>;
              final flat = c['flats'] as Map<String, dynamic>? ?? {};
              return Card(
                child: ListTile(
                  title: Text('${c['title']} (${c['complaint_number']})'),
                  subtitle: Text('Flat ${flat['flat_number'] ?? '-'} • ${c['category']} • Priority: ${c['priority']}'),
                  trailing: widget.isManager
                      ? DropdownButton<String>(
                          value: c['status'] as String,
                          items: _statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                          onChanged: (next) async {
                            if (next == null) return;
                            await SupabaseService.client
                                .from('complaints')
                                .update({'status': next})
                                .eq('id', c['id'] as String);
                            setState(() {});
                          },
                        )
                      : Chip(label: Text(c['status'] as String)),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
