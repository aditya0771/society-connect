import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_providers.dart';

class RoleSwitcherSheet extends ConsumerWidget {
  const RoleSwitcherSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authSessionProvider).valueOrNull;
    if (profile == null) return const SizedBox.shrink();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Switch Authorized Role', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Roles are verified from the server database.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ...profile.roles.map((r) {
              final selected = profile.activeRole?.id == r.id;
              return ListTile(
                leading: Icon(selected ? Icons.check_circle : Icons.verified_user_outlined),
                title: Text(r.role.displayName),
                subtitle: Text(r.societyName ?? 'Platform Wide'),
                selected: selected,
                onTap: () {
                  ref.read(authSessionProvider.notifier).switchRole(r);
                  Navigator.of(context).pop();
                },
              );
            }),
          ],
        ),
      ),
    );
  }
}
