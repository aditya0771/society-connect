import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';

class CommunityHubScreen extends StatefulWidget {
  const CommunityHubScreen({
    super.key,
    required this.societyId,
    required this.isAdmin,
    this.flatId,
  });

  final String societyId;
  final bool isAdmin;
  final String? flatId;

  @override
  State<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends State<CommunityHubScreen> {
  Future<void> _triggerSos(String alertType) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Trigger Emergency SOS ($alertType)',
      message: 'This immediately alerts Security Guards and the Society Secretary.',
      isDestructive: true,
    );
    if (!ok) return;
    final uid = SupabaseService.client.auth.currentUser!.id;
    await SupabaseService.client.from('sos_alerts').insert({
      'society_id': widget.societyId,
      'flat_id': widget.flatId,
      'triggered_by_user_id': uid,
      'alert_type': alertType,
      'message': 'Emergency SOS triggered from SocietyConnect app',
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SOS Alert sent to Security & Secretary!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Community & Operations'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Events & AGM'),
              Tab(text: 'Polls & Voting'),
              Tab(text: 'Emergency SOS'),
              Tab(text: 'Tankers & Lost/Found'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            FutureBuilder<List<dynamic>>(
              future: SupabaseService.client
                  .from('society_events')
                  .select('*')
                  .eq('society_id', widget.societyId)
                  .isFilter('deleted_at', null)
                  .order('starts_at'),
              builder: (_, snap) {
                final events = snap.data ?? [];
                if (events.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.event_outlined,
                    title: 'No Upcoming Events',
                    message: 'AGM schedules and society festivals appear here.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: events.length,
                  itemBuilder: (_, i) {
                    final ev = events[i] as Map<String, dynamic>;
                    return Card(
                      child: ListTile(
                        leading: Icon(ev['is_agm'] == true ? Icons.gavel : Icons.celebration),
                        title: Text(ev['title'] as String),
                        subtitle: Text('${ev['venue']} • ${Formatters.dateTimeIst(DateTime.parse(ev['starts_at'] as String))}'),
                      ),
                    );
                  },
                );
              },
            ),
            FutureBuilder<List<dynamic>>(
              future: SupabaseService.client
                  .from('polls')
                  .select('*, poll_options(*)')
                  .eq('society_id', widget.societyId)
                  .order('created_at', ascending: false),
              builder: (_, snap) {
                final polls = snap.data ?? [];
                if (polls.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.poll_outlined,
                    title: 'No Active Polls',
                    message: 'Society polls and online voting sessions appear here.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: polls.length,
                  itemBuilder: (_, i) {
                    final p = polls[i] as Map<String, dynamic>;
                    final opts = (p['poll_options'] as List<dynamic>? ?? []);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p['question'] as String, style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            ...opts.map((o) => ListTile(
                                  dense: true,
                                  title: Text(o['option_text'] as String),
                                  trailing: OutlinedButton(
                                    onPressed: () async {
                                      final messenger = ScaffoldMessenger.of(context);
                                      final uid = SupabaseService.client.auth.currentUser!.id;
                                      await SupabaseService.client.from('poll_votes').upsert({
                                        'society_id': widget.societyId,
                                        'poll_id': p['id'],
                                        'option_id': o['id'],
                                        'user_id': uid,
                                        'flat_id': widget.flatId,
                                      });
                                      if (mounted) {
                                        messenger.showSnackBar(
                                          const SnackBar(content: Text('Vote recorded!')),
                                        );
                                      }
                                    },
                                    child: const Text('Vote'),
                                  ),
                                )),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.red),
                      onPressed: () => _triggerSos('medical'),
                      icon: const Icon(Icons.medical_services),
                      label: const Text('Medical SOS'),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.deepOrange),
                      onPressed: () => _triggerSos('fire'),
                      icon: const Icon(Icons.local_fire_department),
                      label: const Text('Fire SOS'),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Colors.amber.shade800),
                      onPressed: () => _triggerSos('lift_trapped'),
                      icon: const Icon(Icons.elevator),
                      label: const Text('Lift Trapped'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FutureBuilder<List<dynamic>>(
                  future: SupabaseService.client
                      .from('emergency_contacts')
                      .select('*')
                      .eq('society_id', widget.societyId),
                  builder: (_, snap) {
                    final contacts = snap.data ?? [];
                    return Column(
                      children: contacts
                          .map((c) => Card(
                                child: ListTile(
                                  leading: const Icon(Icons.call),
                                  title: Text(c['label'] as String),
                                  subtitle: Text('${c['category']} • ${c['phone']}'),
                                ),
                              ))
                          .toList(),
                    );
                  },
                ),
              ],
            ),
            FutureBuilder<List<dynamic>>(
              future: SupabaseService.client
                  .from('water_tankers')
                  .select('*')
                  .eq('society_id', widget.societyId)
                  .order('delivery_date', ascending: false),
              builder: (_, snap) {
                final tankers = snap.data ?? [];
                if (tankers.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.water_drop_outlined,
                    title: 'No Water Tanker Logs',
                    message: 'Water tanker deliveries and lost & found records appear here.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: tankers.length,
                  itemBuilder: (_, i) {
                    final t = tankers[i] as Map<String, dynamic>;
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.local_shipping),
                        title: Text('${t['capacity_liters']} Liters • ${t['vehicle_number'] ?? ''}'),
                        subtitle: Text('Cost: ${Formatters.inr((t['cost'] as num?) ?? 0)}'),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
