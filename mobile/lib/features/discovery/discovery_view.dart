import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/design.dart';

class VisibilityControls extends StatelessWidget {
  const VisibilityControls(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.visible
                    ? const Color(0xFF2E9D65)
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                c.visible
                    ? 'Visible · ${c.visibleMinutes} min left'
                    : 'Invisible',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Icon(
              c.visible
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 21,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          c.visible
              ? 'Your exact location stays private.'
              : 'Say hello when you’re ready.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (c.removalPending)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Going invisible when connected. Nearby access expires shortly.',
            ),
          ),
        const SizedBox(height: 12),
        if (c.visible)
          OutlinedButton(
            onPressed: () => c.stopPresence(cancel: true),
            child: const Text('Go invisible'),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final m in [15, 30, 60])
                OutlinedButton(
                  onPressed: c.busy ? null : () => c.startVisibility(m),
                  child: Text('$m min'),
                ),
            ],
          ),
      ],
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
      const SizedBox(height: 10),
      Text(
        'A new connection\ncould be around the corner.',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 16),
      VisibilityControls(c),
      SectionTitle(
        'People nearby',
        action: 'Refresh',
        onAction: () => c.run(() async {
          await c.refreshFix();
          await c.refreshDiscovery();
        }),
      ),
      if (c.discoveryState == 'loading')
        const SocialSkeleton()
      else if (c.nearbyCards.isEmpty)
        EmptyState(
          c.discoveryState == 'offline'
              ? Icons.wifi_off_rounded
              : Icons.people_outline_rounded,
          switch (c.discoveryState) {
            'hidden' => 'Your next hello starts here',
            'accuracy' => 'Let’s find a clearer signal',
            'offline' => 'You’re offline',
            'failure' => 'Couldn’t load people',
            _ => 'A quiet moment nearby',
          },
          switch (c.discoveryState) {
            'hidden' =>
              'Choose how long to be visible. Both people choose to join.',
            'accuracy' => 'Try refreshing near a window or outdoors.',
            'offline' => 'Connect to the internet and try again.',
            'failure' => 'Please try again in a moment.',
            _ => 'No participating people within about 500 m right now. Pull down to refresh.',
          },
        )
      else ...[
        Text(
          'Within about 500 m',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        for (final p in c.nearbyCards)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: openProfile == null
                      ? null
                      : () => openProfile!(p['id'] as String),
                  borderRadius: BorderRadius.circular(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SocialAvatar(
                        backend: c.backend,
                        assetId: p['avatar_id'] as String?,
                        name: p['display_name'] as String? ?? '',
                        size: 58,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p['display_name'] as String? ?? '',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if ((p['bio'] as String? ?? '').isNotEmpty)
                              Text(
                                p['bio'] as String,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if ((p['interests'] as List? ?? []).isNotEmpty)
                              Text(
                                (p['interests'] as List).join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: c.busy
                        ? null
                        : () => c.mutate('request_chat', {'target': p['id']}),
                    child: const Text('Request chat'),
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(),
              ],
            ),
          ),
      ],
      if (c.nearbyCursor != null)
        TextButton(
          onPressed: () => c.refreshDiscovery(cursor: c.nearbyCursor),
          child: const Text('More people'),
        ),
    ],
  );
}
