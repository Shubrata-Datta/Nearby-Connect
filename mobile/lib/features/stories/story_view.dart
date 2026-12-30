import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/capture.dart';
import '../../core/backend.dart';
import 'story_controller.dart';
import 'protected_media.dart';
import '../safety/safety_view.dart';

class StoryFeed extends StatelessWidget {
  const StoryFeed(
    this.c, {
    super.key,
    required this.openStory,
    this.onPlaylist,
  });
  final AppController c;
  final void Function(String) openStory;
  final void Function(List<String>)? onPlaylist;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final audience in ['own', 'friends', 'nearby']) ...[
        Text(switch (audience) {
          'own' => 'Your Stories',
          'friends' => 'Friends Stories',
          _ => 'Nearby Stories',
        }, style: Theme.of(context).textTheme.titleLarge),
        ApiPanel(
          c: c,
          operation: 'list_stories',
          args: {'audience': audience},
          builder: (data) => Column(
            children: [
              if ((data['items'] as List? ?? []).isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No Stories to show.'),
                ),
              for (final s in data['items'] as List? ?? [])
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.auto_stories_outlined),
                    title: Text(s['author']['display_name'] as String),
                    subtitle: Text('${s['audience']} · ${s['kind']} Story'),
                    onTap: () {
                      onPlaylist?.call(
                        (data['items'] as List)
                            .map((v) => v['id'] as String)
                            .toList(),
                      );
                      openStory(s['id'] as String);
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

class CreateStory extends StatefulWidget {
  const CreateStory(this.c, {super.key});
  final AppController c;
  @override
  State<CreateStory> createState() => _CreateStoryState();
}

class _CreateStoryState extends State<CreateStory> {
  final text = TextEditingController();
  String audience = 'friends';
  String clientId = const Uuid().v4();
  XFile? selected;
  String? mediaKind, assetId;
  String mediaRequestId = const Uuid().v4();
  bool mediaReady = false, locked = false;
  String? draftId;
  double? progress;
  Future<void> pick(String kind) => widget.c.run(() async {
    final picker = ImagePicker();
    final file = kind == 'photo'
        ? await picker.pickImage(source: ImageSource.gallery)
        : await picker.pickVideo(
            source: ImageSource.gallery,
            maxDuration: const Duration(seconds: 15),
          );
    if (file == null || !mounted) return;
    final bytes = await file.length();
    if (bytes > (kind == 'photo' ? 8388608 : 26214400)) {
      throw const FormatException('File too large');
    }
    setState(() {
      selected = file;
      mediaKind = kind;
      assetId = null;
      mediaReady = false;
      mediaRequestId = const Uuid().v4();
    });
  });
  Future<void> upload() => widget.c.run(() async {
    final file = selected;
    if (file == null) return;
    final extension = file.name.toLowerCase().split('.').last;
    final mime = switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'jpg' || 'jpeg' => 'image/jpeg',
      'mov' => 'video/quicktime',
      'mp4' => 'video/mp4',
      _ => throw const FormatException('Unsupported media'),
    };
    final bytes = await file.readAsBytes();
    final info = await widget.c.backend.call('begin_media', {
      'client_id': mediaRequestId,
      'kind': mediaKind,
      'mime': mime,
      'bytes': bytes.length,
    });
    assetId = info['id'] as String;
    if (info['state'] != 'ready') {
      await widget.c.backend.uploadMedia(assetId!, bytes, mime, (value) {
        if (mounted) setState(() => progress = value);
      });
    }
    if (mounted) {
      setState(() {
        mediaReady = true;
        progress = null;
      });
    }
  });
  Future<void> discard() => widget.c.run(() async {
    if (assetId != null) {
      await widget.c.backend.call('discard_media', {'asset_id': assetId});
    }
    if (mounted) {
      setState(() {
        selected = null;
        assetId = null;
        mediaReady = false;
        progress = null;
        locked = false;
        clientId = const Uuid().v4();
      });
    }
  });
  Future<void> discardPost() => widget.c.run(() async {
    if (locked) {
      if (draftId == null) {
        final draft = selected == null
            ? await widget.c.backend.call('create_draft', {
                'client_id': clientId,
                'kind': 'text',
                'audience': audience,
                'body': text.text,
              })
            : await widget.c.backend.call('attach_media_draft', {
                'client_id': clientId,
                'asset_id': assetId,
                'audience': audience,
              });
        draftId = draft['id'] as String;
      }
      await widget.c.backend.call('delete_story', {'story_id': draftId});
      if (assetId != null) {
        await widget.c.backend.call('discard_media', {'asset_id': assetId});
      }
    }
    if (mounted) {
      setState(() {
        locked = false;
        selected = null;
        assetId = null;
        mediaReady = false;
        progress = null;
        draftId = null;
        clientId = const Uuid().v4();
      });
    }
    await widget.c.refresh();
  });
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Create a Story', style: Theme.of(context).textTheme.headlineSmall),
      const Text(
        'Stories expire after 24 hours. Screenshots may still be possible on iPhone. External cameras cannot be controlled.',
      ),
      DropdownButtonFormField<String>(
        initialValue: audience,
        decoration: const InputDecoration(labelText: 'Audience'),
        items: const [
          DropdownMenuItem(value: 'friends', child: Text('Friends')),
          DropdownMenuItem(value: 'nearby', child: Text('Nearby')),
        ],
        onChanged: widget.c.busy || locked
            ? null
            : (v) => setState(() => audience = v ?? 'friends'),
      ),
      if (selected == null)
        TextField(
          controller: text,
          readOnly: locked,
          maxLength: 500,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Your Story'),
        ),
      if (!locked && selected == null)
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: widget.c.busy ? null : () => pick('photo'),
              icon: const Icon(Icons.photo_outlined),
              label: const Text('Choose photo'),
            ),
            OutlinedButton.icon(
              onPressed: widget.c.busy ? null : () => pick('video'),
              icon: const Icon(Icons.videocam_outlined),
              label: const Text('Choose short video'),
            ),
          ],
        ),
      if (selected != null) ...[
        Text(
          mediaKind == 'photo'
              ? 'Photo: up to 8 MB'
              : 'Video: up to 15 seconds and 25 MB',
        ),
        if (progress != null)
          LinearProgressIndicator(
            value: progress == 1 ? null : progress,
            semanticsLabel: progress == 1
                ? 'Validating and removing metadata'
                : 'Sending media',
          ),
        if (mediaReady)
          ProtectedMedia(
            widget.c.backend,
            assetId!,
            mediaKind!,
            thumbnail: true,
          )
        else
          OutlinedButton(
            onPressed: widget.c.busy ? null : upload,
            child: const Text('Upload and process private preview'),
          ),
        TextButton(
          onPressed: widget.c.busy ? null : discard,
          child: const Text('Discard media'),
        ),
      ],
      FilledButton(
        onPressed: widget.c.busy || (selected != null && !mediaReady)
            ? null
            : () => widget.c.run(() async {
                if (selected == null && text.text.trim().isEmpty) {
                  throw const ApiFailure('INVALID_INPUT');
                }
                setState(() => locked = true);
                final draft = selected == null
                    ? await widget.c.backend.call('create_draft', {
                        'client_id': clientId,
                        'kind': 'text',
                        'audience': audience,
                        'body': text.text,
                      })
                    : await widget.c.backend.call('attach_media_draft', {
                        'client_id': clientId,
                        'asset_id': assetId,
                        'audience': audience,
                      });
                draftId = draft['id'] as String;
                await widget.c.backend.call('publish_story', {
                  'story_id': draft['id'],
                });
                if (!mounted) return;
                setState(() {
                  text.clear();
                  clientId = const Uuid().v4();
                  selected = null;
                  assetId = null;
                  mediaReady = false;
                  locked = false;
                  draftId = null;
                });
                widget.c.notice = 'Story published to $audience.';
                await widget.c.refresh();
              }),
        child: Text(locked ? 'Retry post to $audience' : 'Post to $audience'),
      ),
      if (locked)
        ConfirmAction(
          label: 'Discard post attempt',
          explanation: 'Remove any Story created by this attempt, including a post whose confirmation was lost? Your text remains available to edit.',
          action: discardPost,
        ),
    ],
  );
}

class StoryViewer extends StatefulWidget {
  const StoryViewer(
    this.c,
    this.id, {
    super.key,
    this.capture,
    this.onNext,
    this.onPrevious,
  });
  final AppController c;
  final String id;
  final CapturePort? capture;
  final VoidCallback? onNext, onPrevious;
  @override
  State<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<StoryViewer> {
  late final viewer = StoryController(
    widget.c.backend,
    widget.capture ?? DeviceCapture(),
  );
  final reply = TextEditingController();
  int revision = 0;
  String? clientId;
  @override
  void initState() {
    super.initState();
    revision = widget.c.authorizationRevision;
    widget.c.addListener(invalidated);
    unawaited(viewer.open(widget.id));
  }

  void invalidated() {
    unawaited(viewer.setInhibited(widget.c.busy));
    if (revision != widget.c.authorizationRevision) {
      revision = widget.c.authorizationRevision;
      viewer.obscure();
      if (!widget.c.busy) unawaited(viewer.validate());
    }
  }

  @override
  void dispose() {
    widget.c.removeListener(invalidated);
    reply.dispose();
    viewer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: viewer,
    builder: (context, _) {
      final s = viewer.story;
      if (s == null) {
        return Column(
          children: [
            const Icon(Icons.shield_outlined, size: 64),
            Text(viewer.error ?? 'Verifying Story access…'),
            if (widget.onNext != null)
              TextButton(
                onPressed: widget.onNext,
                child: const Text('Next Story'),
              ),
            if (viewer.paused)
              TextButton(
                onPressed: () => viewer.setPaused(false),
                child: const Text('Resume Story'),
              ),
            TextButton(
              onPressed: viewer.validate,
              child: const Text('Retry Story'),
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              if (widget.onPrevious != null)
                TextButton(
                  onPressed: widget.onPrevious,
                  child: const Text('Previous Story'),
                ),
              if (widget.onNext != null)
                TextButton(
                  onPressed: widget.onNext,
                  child: const Text('Next Story'),
                ),
            ],
          ),
          Text(
            s['author']['display_name'] as String,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            s['may_capture'] == true
                ? 'Capture allowed for current friend or owner'
                : 'Screenshot restricted on supported Android devices. iPhone limits apply.',
          ),
          if (s['asset_id'] != null)
            ProtectedMedia(
              widget.c.backend,
              s['asset_id'] as String,
              s['kind'] as String,
              key: ValueKey(s['asset_id']),
            ),
          if (s['body'] != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  s['body'] as String? ?? '',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
          TextButton(
            onPressed: () => viewer.setPaused(!viewer.paused),
            child: const Text('Pause / resume'),
          ),
          if (s['author']['id'] == widget.c.backend.userId)
            ConfirmAction(
              label: 'Delete Story',
              explanation:
                  'This Story becomes unavailable immediately. Delete it?',
              action: () =>
                  widget.c.mutate('delete_story', {'story_id': widget.id}),
            )
          else ...[
            if (s['conversation_id'] != null)
              TextField(
                controller: reply,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Reply in accepted chat',
                ),
              ),
            FilledButton(
              onPressed: widget.c.busy
                  ? null
                  : () => widget.c.run(() async {
                      clientId ??= const Uuid().v4();
                      await widget.c.backend.call('reply_story', {
                        'story_id': widget.id,
                        if (s['conversation_id'] != null) ...{
                          'client_id': clientId,
                          'body': reply.text,
                        },
                      });
                      reply.clear();
                      clientId = null;
                      await widget.c.refresh();
                    }),
              child: Text(
                s['conversation_id'] == null ? 'Request chat' : 'Send reply',
              ),
            ),
            BlockAction(widget.c, s['author']['id'] as String),
            ReportAction(widget.c, 'story', widget.id),
          ],
        ],
      );
    },
  );
}
