import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, required this.societyId, required this.canManage});
  final String societyId;
  final bool canManage;

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  Future<void> _createAnnouncementDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'important_notice';
    bool urgent = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('New Announcement'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: category,
                  items: const [
                    DropdownMenuItem(value: 'agm', child: Text('AGM')),
                    DropdownMenuItem(value: 'society_meeting', child: Text('Society Meeting')),
                    DropdownMenuItem(value: 'festival', child: Text('Festival')),
                    DropdownMenuItem(value: 'water_supply', child: Text('Water Supply')),
                    DropdownMenuItem(value: 'electricity_shutdown', child: Text('Electricity Shutdown')),
                    DropdownMenuItem(value: 'repairs', child: Text('Repairs')),
                    DropdownMenuItem(value: 'emergency', child: Text('Emergency')),
                    DropdownMenuItem(value: 'society_rules', child: Text('Society Rules')),
                    DropdownMenuItem(value: 'important_notice', child: Text('Important Notice')),
                  ],
                  onChanged: (v) => setModal(() => category = v ?? 'important_notice'),
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: 8),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
                CheckboxListTile(
                  value: urgent,
                  onChanged: (v) => setModal(() => urgent = v ?? false),
                  title: const Text('Urgent Push Notice'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (titleCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) return;
                final uid = SupabaseService.client.auth.currentUser!.id;
                await SupabaseService.client.from('announcements').insert({
                  'society_id': widget.societyId,
                  'category': category,
                  'title': titleCtrl.text.trim(),
                  'description': descCtrl.text.trim(),
                  'is_urgent': urgent,
                  'created_by': uid,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements & Notices')),
      floatingActionButton: widget.canManage
          ? FloatingActionButton.extended(
              onPressed: _createAnnouncementDialog,
              icon: const Icon(Icons.campaign),
              label: const Text('New Notice'),
            )
          : null,
      body: FutureBuilder<List<dynamic>>(
        future: SupabaseService.client
            .from('announcements')
            .select('*')
            .eq('society_id', widget.societyId)
            .isFilter('deleted_at', null)
            .order('publish_at', ascending: false),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.campaign_outlined,
              title: 'No Announcements',
              message: 'Society circulars and AGM notices will appear here.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final a = items[i] as Map<String, dynamic>;
              final isUrgent = a['is_urgent'] as bool? ?? false;
              return Card(
                child: ListTile(
                  leading: Icon(isUrgent ? Icons.warning_amber : Icons.campaign, color: isUrgent ? Colors.red : null),
                  title: Text(a['title'] as String),
                  subtitle: Text('${a['description']}\n${Formatters.dateTimeIst(DateTime.parse(a['publish_at'] as String))}'),
                  onTap: () async {
                    final uid = SupabaseService.client.auth.currentUser?.id;
                    if (uid != null) {
                      await SupabaseService.client.from('announcement_reads').upsert({
                        'announcement_id': a['id'],
                        'user_id': uid,
                      });
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
