import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/design.dart';
import '../stories/local_preview.dart';

class AvatarEditor extends StatefulWidget {
  const AvatarEditor(this.c, {super.key});
  final AppController c;
  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  @override
  void initState() {
    super.initState();
    final c = widget.c;
    if (c.drafts.owner == null) {
      c.drafts.identify(c.backend.userId, c.backend.sessionIdentity);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.c.drafts,
    builder: (context, _) {
      final c = widget.c, d = c.drafts.avatar;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (d.file != null)
            LocalPreview(d.file!, 'photo', key: ValueKey(d.file!.path))
          else
            Center(
              child: SocialAvatar(
                backend: c.backend,
                assetId: c.me?['avatar_id'] as String?,
                name: c.me?['display_name'] as String? ?? '',
                size: 100,
              ),
            ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: d.locked || c.busy
                ? null
                : () => c.drafts.pick('avatar', 'photo'),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Choose profile photo'),
          ),
          if (d.error != null)
            Text(
              d.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (d.working) ...[
            LinearProgressIndicator(value: d.progress == 1 ? null : d.progress),
            Semantics(liveRegion: true, child: Text('${d.phase}…')),
          ],
          if (d.file != null) ...[
            FilledButton(
              onPressed: c.busy || d.working
                  ? null
                  : () => c.run(() async {
                      await c.drafts.share(profile: true);
                      c.notice = 'Profile photo updated.';
                      await c.refresh();
                    }),
              child: Text(d.locked ? 'Retry saving photo' : 'Save photo'),
            ),
            TextButton(
              onPressed: c.busy
                  ? null
                  : () => c.run(() async {
                      await c.drafts.discard(profile: true);
                    }),
              child: const Text('Discard photo'),
            ),
          ],
          if (c.me?['avatar_id'] != null)
            TextButton(
              onPressed: c.busy
                  ? null
                  : () => c.mutate('save_avatar', {'asset_id': null}),
              child: const Text('Remove profile photo'),
            ),
        ],
      );
    },
  );
}
