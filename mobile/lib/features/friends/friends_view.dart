import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../chat/chat_view.dart';

class FriendsView extends StatelessWidget {
  const FriendsView(this.c, {super.key, required this.openProfile});
  final AppController c;
  final void Function(String) openProfile;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Friends', style: Theme.of(context).textTheme.titleLarge),
      ApiPanel(
        c: c,
        operation: 'list_friends',
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              const Text('No confirmed friends yet.'),
            for (final p in data['items'] as List? ?? [])
              ListTile(
                title: Text(p['display_name'] as String),
                onTap: () => openProfile(p['id'] as String),
              ),
          ],
        ),
      ),
      Text('Friend requests', style: Theme.of(context).textTheme.titleLarge),
      ApiPanel(
        c: c,
        operation: 'list_friends',
        args: const {'kind': 'requests'},
        builder: (data) => Column(
          children: [
            for (final r in data['items'] as List? ?? [])
              Card(
                child: Column(
                  children: [
                    ListTile(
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
      Text('Blocked users', style: Theme.of(context).textTheme.titleLarge),
      const Text(
        'Unblocking does not restore old chats, requests or friendships.',
      ),
      ApiPanel(
        c: c,
        operation: 'list_blocks',
        builder: (data) => Column(
          children: [
            for (final p in data['items'] as List? ?? [])
              ListTile(
                title: Text(p['display_name'] as String),
                trailing: TextButton(
                  onPressed: () =>
                      c.mutate('unblock_user', {'target': p['id']}),
                  child: const Text('Unblock'),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
