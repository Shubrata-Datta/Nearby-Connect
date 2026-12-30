import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';

class VisibilityControls extends StatelessWidget {
  const VisibilityControls(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            c.visible
                ? 'Visible for ${c.visibleMinutes} more minutes'
                : 'Invisible',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Your exact position is never shown. Both people choose visibility.',
          ),
          if (c.removalPending)
            const Text('Removal pending. Retrying when connected.'),
          if (c.visible)
            OutlinedButton(
              onPressed: () => c.stopPresence(cancel: true),
              child: const Text('Go invisible'),
            )
          else
            Wrap(
              spacing: 8,
              children: [
                for (final m in [15, 30, 60])
                  FilledButton.tonal(
                    onPressed: c.busy ? null : () => c.startVisibility(m),
                    child: Text('Visible $m min'),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class DiscoveryView extends StatelessWidget {
  const DiscoveryView(this.c, {super.key, this.openProfile});
  final AppController c;
  final void Function(String)? openProfile;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      VisibilityControls(c),
      Text('People nearby', style: Theme.of(context).textTheme.headlineSmall),
      Text(switch (c.discoveryState) {
        'hidden' => 'Choose a visibility duration to join Nearby.',
        'accuracy' =>
          'An accurate, fresh location is needed. Try again outdoors.',
        'empty' => 'No participating people nearby right now.',
        'offline' => 'You are offline. Nearby results are cleared.',
        'failure' => 'Nearby is unavailable. Please retry.',
        _ => 'Within about 500 m. Phone locations can be approximate.',
      }),
      TextButton.icon(
        onPressed: () => c.run(() async {
          await c.refreshFix();
          await c.refreshDiscovery();
        }),
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh Nearby'),
      ),
      for (final card in c.nearbyCards)
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(card['display_name'] as String? ?? 'Nearby member'),
            subtitle: Text(
              'Within about 500 m\n${(card['interests'] as List? ?? []).join(', ')}',
            ),
            isThreeLine: true,
            onTap: openProfile == null
                ? null
                : () => openProfile!(card['id'] as String),
          ),
        ),
      if (c.nearbyCursor != null)
        TextButton(
          onPressed: () => c.refreshDiscovery(cursor: c.nearbyCursor),
          child: const Text('More people'),
        ),
    ],
  );
}
