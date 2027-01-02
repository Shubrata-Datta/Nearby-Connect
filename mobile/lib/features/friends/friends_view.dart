import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/design.dart';
import '../chat/chat_view.dart';

class FriendsView extends StatelessWidget {
  const FriendsView(this.c, {super.key, required this.openProfile});
  final AppController c;
  final void Function(String) openProfile;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Friend requests'),
      ApiPanel(
        c: c,
        operation: 'list_friends',
        args: const {'kind': 'requests'},
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Text(
                  'You’re all caught up.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final r in data['items'] as List? ?? [])
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  children: [
                    ListTile(
                      leading: SocialAvatar(
                        backend: c.backend,
                        assetId: r['profile']['avatar_id'] as String?,
                        name: r['profile']['display_name'] as String? ?? '',
                      ),
                      title: Text(r['profile']['display_name'] as String),
                      onTap: () => openProfile(r['profile']['id'] as String),
                    ),
                    RequestFriendActions(
                      c,
                      Map<String, dynamic>.from(r as Map),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SectionTitle('Your friends'),
      ApiPanel(
        c: c,
        operation: 'list_friends',
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              const EmptyState(
                Icons.people_outline_rounded,
                'Good people, closer.',
                'Friendship begins with an accepted chat and a separate friend request.',
              ),
            for (final p in data['items'] as List? ?? [])
              ListTile(
                leading: SocialAvatar(
                  backend: c.backend,
                  assetId: p['avatar_id'] as String?,
                  name: p['display_name'] as String? ?? '',
                ),
                title: Text(p['display_name'] as String),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openProfile(p['id'] as String),
              ),
          ],
        ),
      ),
    ],
  );
}
