import 'package:flutter/material.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';

class ParkingScreen extends StatefulWidget {
  const ParkingScreen({super.key, required this.societyId, required this.canManage});
  final String societyId;
  final bool canManage;

  @override
  State<ParkingScreen> createState() => _ParkingScreenState();
}

class _ParkingScreenState extends State<ParkingScreen> {
  Future<void> _addSlotDialog() async {
    final slotCtrl = TextEditingController();
    final chargeCtrl = TextEditingController(text: '300');
    String type = 'four_wheeler';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Add Parking Slot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: slotCtrl, decoration: const InputDecoration(labelText: 'Slot Number (e.g. P-4W-12)')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: type,
                items: const [
                  DropdownMenuItem(value: 'two_wheeler', child: Text('Two-Wheeler')),
                  DropdownMenuItem(value: 'four_wheeler', child: Text('Four-Wheeler')),
                  DropdownMenuItem(value: 'visitor', child: Text('Visitor Parking')),
                  DropdownMenuItem(value: 'ev_charging', child: Text('EV Charging')),
                ],
                onChanged: (v) => setModal(() => type = v ?? 'four_wheeler'),
                decoration: const InputDecoration(labelText: 'Slot Type'),
              ),
              const SizedBox(height: 8),
              TextField(controller: chargeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly Charge (₹)')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (slotCtrl.text.trim().isEmpty) return;
                await SupabaseService.client.from('parking_slots').insert({
                  'society_id': widget.societyId,
                  'slot_number': slotCtrl.text.trim(),
                  'vehicle_type': type,
                  'monthly_charge': double.tryParse(chargeCtrl.text) ?? 0,
                  'is_visitor_slot': type == 'visitor',
                });
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Parking Management')),
      floatingActionButton: widget.canManage
          ? FloatingActionButton.extended(
              onPressed: _addSlotDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add Slot'),
            )
          : null,
      body: FutureBuilder<List<dynamic>>(
        future: SupabaseService.client
            .from('parking_slots')
            .select('*, parking_allocations(vehicle_number, is_active, flats(flat_number))')
            .eq('society_id', widget.societyId)
            .isFilter('deleted_at', null)
            .order('slot_number'),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final slots = snap.data ?? [];
          if (slots.isEmpty) {
            return const EmptyStateView(
              icon: Icons.local_parking,
              title: 'No Parking Slots',
              message: 'Add two-wheeler, four-wheeler, and visitor parking slots.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: slots.length,
            itemBuilder: (_, i) {
              final s = slots[i] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.local_parking),
                  title: Text('${s['slot_number']} • ${s['vehicle_type']}'),
                  subtitle: Text('Zone: ${s['floor_or_zone']} • ${Formatters.inr((s['monthly_charge'] as num?) ?? 0)}/mo'),
                  trailing: Chip(label: Text((s['is_occupied'] as bool? ?? false) ? 'Occupied' : 'Available')),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
