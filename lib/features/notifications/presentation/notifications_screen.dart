import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.societyId});
  final String societyId;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  Widget build(BuildContext context) {
    final uid = SupabaseService.client.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: uid == null
          ? const SizedBox.shrink()
          : FutureBuilder<List<dynamic>>(
              future: SupabaseService.client
                  .from('notifications')
                  .select('*')
                  .eq('user_id', uid)
                  .order('created_at', ascending: false)
                  .limit(50),
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data ?? [];
                if (items.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.notifications_none,
                    title: 'All Caught Up',
                    message: 'Maintenance, visitor, complaint, and notice alerts appear here.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final n = items[i] as Map<String, dynamic>;
                    final read = n['is_read'] as bool? ?? false;
                    return Card(
                      child: ListTile(
                        leading: Icon(read ? Icons.notifications_none : Icons.notifications_active),
                        title: Text(n['title'] as String),
                        subtitle: Text('${n['body']}\n${Formatters.dateTimeIst(DateTime.parse(n['created_at'] as String))}'),
                        onTap: () async {
                          await SupabaseService.client
                              .from('notifications')
                              .update({'is_read': true, 'read_at': DateTime.now().toUtc().toIso8601String()})
                              .eq('id', n['id'] as String);
                          setState(() {});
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
