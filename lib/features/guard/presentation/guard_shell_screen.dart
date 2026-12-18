import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../auth/presentation/role_switcher_sheet.dart';
import '../../visitors/presentation/visitors_screen.dart';

class GuardShellScreen extends ConsumerStatefulWidget {
  const GuardShellScreen({super.key});

  @override
  ConsumerState<GuardShellScreen> createState() => _GuardShellScreenState();
}

class _GuardShellScreenState extends ConsumerState<GuardShellScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    final societyId = profile?.activeSocietyId ?? '';

    final tabs = [
      _GuardHomeTab(societyId: societyId, onTabChange: (i) => setState(() => _index = i)),
      VisitorsScreen(societyId: societyId, isGuardMode: true),
      _GuardAttendanceTab(societyId: societyId, userId: profile?.userId ?? ''),
      _GuardProfileTab(profileName: profile?.fullName ?? 'Security Guard', phone: profile?.phone ?? ''),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Security Gate Desk'),
        actions: [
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
      body: societyId.isEmpty
          ? const EmptyStateView(
              icon: Icons.security,
              title: 'No Gate Assigned',
              message: 'Contact Secretary to assign your Security Guard society.',
            )
          : tabs[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.badge_outlined), label: 'Visitors'),
          NavigationDestination(icon: Icon(Icons.access_time), label: 'Attendance'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}

class _GuardHomeTab extends StatelessWidget {
  const _GuardHomeTab({required this.societyId, required this.onTabChange});
  final String societyId;
  final ValueChanged<int> onTabChange;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return FutureBuilder<List<dynamic>>(
      future: SupabaseService.client
          .from('visitors')
          .select('status, expected_date')
          .eq('society_id', societyId)
          .eq('expected_date', today),
      builder: (ctx, snap) {
        final rows = snap.data ?? [];
        final expected = rows.where((r) => r['status'] == 'pre_approved').length;
        final pending = rows.where((r) => r['status'] == 'pending').length;
        final inside = rows.where((r) => r['status'] == 'checked_in').length;
        final completed = rows.where((r) => r['status'] == 'checked_out').length;

        return GridView.count(
          padding: const EdgeInsets.all(16),
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            StatCard(title: 'Expected Visitors', value: '$expected', icon: Icons.verified_user, onTap: () => onTabChange(1)),
            StatCard(title: 'Pending Approvals', value: '$pending', icon: Icons.hourglass_top, onTap: () => onTabChange(1)),
            StatCard(title: 'Inside Society', value: '$inside', icon: Icons.login, onTap: () => onTabChange(1)),
            StatCard(title: 'Completed Visits', value: '$completed', icon: Icons.check_circle_outline, onTap: () => onTabChange(1)),
          ],
        );
      },
    );
  }
}

class _GuardAttendanceTab extends StatefulWidget {
  const _GuardAttendanceTab({required this.societyId, required this.userId});
  final String societyId;
  final String userId;

  @override
  State<_GuardAttendanceTab> createState() => _GuardAttendanceTabState();
}

class _GuardAttendanceTabState extends State<_GuardAttendanceTab> {
  bool _busy = false;

  Future<Position?> _tryLocation() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      return await Geolocator.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }

  Future<void> _startShift() async {
    setState(() => _busy = true);
    try {
      final pos = await _tryLocation();
      await SupabaseService.client.from('attendance').insert({
        'society_id': widget.societyId,
        'user_id': widget.userId,
        'start_latitude': pos?.latitude,
        'start_longitude': pos?.longitude,
        'status': 'on_duty',
      });
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _endShift(String attendanceId) async {
    final ok = await showConfirmDialog(
      context,
      title: 'End Shift',
      message: 'Once submitted, shift attendance records are locked and cannot be modified.',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final pos = await _tryLocation();
      await SupabaseService.client.from('attendance').update({
        'shift_end_at': DateTime.now().toUtc().toIso8601String(),
        'end_latitude': pos?.latitude,
        'end_longitude': pos?.longitude,
      }).eq('id', attendanceId);
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: SupabaseService.client
          .from('attendance')
          .select('*')
          .eq('user_id', widget.userId)
          .order('shift_start_at', ascending: false)
          .limit(30),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data ?? [];
        final onDutyShifts = rows.cast<Map<String, dynamic>>().where((r) => r['status'] == 'on_duty');
        final activeShift = onDutyShifts.isEmpty ? null : onDutyShifts.first;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: activeShift == null
                    ? FilledButton.icon(
                        onPressed: _busy ? null : _startShift,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Mark Shift Start (Server Timestamp)'),
                      )
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                        onPressed: _busy ? null : () => _endShift(activeShift['id'] as String),
                        icon: const Icon(Icons.stop),
                        label: const Text('Mark Shift End & Lock Record'),
                      ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: rows.length,
                itemBuilder: (_, i) {
                  final a = rows[i] as Map<String, dynamic>;
                  final start = DateTime.parse(a['shift_start_at'] as String);
                  final end = a['shift_end_at'] != null ? DateTime.parse(a['shift_end_at'] as String) : null;
                  return Card(
                    child: ListTile(
                      leading: Icon(a['is_locked'] == true ? Icons.lock : Icons.timelapse),
                      title: Text('${a['attendance_date']} • ${(a['status'] as String).toUpperCase()}'),
                      subtitle: Text(
                        'In: ${Formatters.dateTimeIst(start)}${end != null ? '\nOut: ${Formatters.dateTimeIst(end)}' : ''}',
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GuardProfileTab extends ConsumerWidget {
  const _GuardProfileTab({required this.profileName, required this.phone});
  final String profileName;
  final String phone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.security),
            title: Text(profileName),
            subtitle: Text('Security Guard • $phone'),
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
