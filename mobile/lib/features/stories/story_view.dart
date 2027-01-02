import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/backend.dart';
import '../../core/capture.dart';
import '../../core/design.dart';
import '../safety/safety_view.dart';
import 'story_controller.dart';
import 'protected_media.dart';
import 'local_preview.dart';

class StoryFeed extends StatelessWidget {
  const StoryFeed(
    this.c, {
    super.key,
    required this.openStory,
    this.onPlaylist,
    this.onCreate,
    this.onlyOwn = false,
  });
  final AppController c;
  final void Function(String) openStory;
  final void Function(List<String>)? onPlaylist;
  final VoidCallback? onCreate;
  final bool onlyOwn;
  Widget circle(BuildContext context, Map s, List items) {
    final author = s['author'] as Map? ?? {};
    return Semantics(
      button: true,
      label: 'View ${author['display_name']} Story',
      child: InkWell(
        onTap: () {
          onPlaylist?.call(items.map((v) => v['id'] as String).toList());
          openStory(s['id'] as String);
        },
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 84,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocialAvatar(
                backend: c.backend,
                assetId: author['avatar_id'] as String?,
                name: author['display_name'] as String? ?? '',
                size: 68,
                ring: true,
                viewed: c.viewedStories.contains(s['id']),
              ),
              const SizedBox(height: 7),
              Text(
                author['id'] == c.backend.userId
                    ? 'You'
                    : author['display_name'] as String? ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget rail(BuildContext context, List items, {bool create = false}) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (create)
              Semantics(
                button: true,
                label: 'Add your Story',
                child: InkWell(
                  onTap: onCreate,
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: 84,
                    child: Column(
                      children: [
                        SizedBox(
                          width: 68,
                          height: 68,
                          child: Stack(
                            children: [
                              SocialAvatar(
                                backend: c.backend,
                                assetId: c.me?['avatar_id'] as String?,
                                name: c.me?['display_name'] as String? ?? '',
                                size: 64,
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    border: Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                      width: 3,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.add,
                                    size: 16,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'Your Story',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            for (final s in items)
              circle(context, Map<String, dynamic>.from(s as Map), items),
            if (create && items.isEmpty)
              SizedBox(
                width: 180,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 0, 0),
                  child: Text(
                    'A small moment can start a good conversation.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
          ],
        ),
      );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!onlyOwn) ...[
        const SectionTitle('Friends Stories'),
        ApiPanel(
          c: c,
          operation: 'list_stories',
          args: const {'audience': 'friends'},
          builder: (data) =>
              rail(context, data['items'] as List? ?? [], create: true),
        ),
      ],
      ApiPanel(
        c: c,
        operation: 'list_stories',
        args: const {'audience': 'own'},
        builder: (data) {
          final items = data['items'] as List? ?? [];
          if (items.isEmpty) {
            return onlyOwn
                ? const EmptyState(
                    Icons.auto_stories_outlined,
                    'Your moments, your way.',
                    'Stories you share will appear here for 24 hours.',
                  )
                : const SizedBox.shrink();
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Your shared moments'),
              rail(context, items),
            ],
          );
        },
      ),
      if (!onlyOwn) ...[
        const SectionTitle('Nearby Stories'),
        ApiPanel(
          c: c,
          operation: 'list_stories',
          args: const {'audience': 'nearby'},
          builder: (data) {
            final items = data['items'] as List? ?? [];
            return items.isEmpty
                ? EmptyState(
                    Icons.explore_outlined,
                    c.visible
                        ? 'A fresh page nearby.'
                        : 'A little closer, when you choose.',
                    c.visible
                        ? 'Share a moment with people around you.'
                        : 'Go visible to discover moments within about 500 m.',
                  )
                : rail(context, items);
          },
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
  late final text = TextEditingController(text: widget.c.drafts.story.text);
  @override
  void initState() {
    super.initState();
    final c = widget.c;
    if (c.drafts.owner == null) {
      c.drafts.identify(c.backend.userId, c.backend.sessionIdentity);
    }
    text.addListener(() => c.drafts.story.text = text.text);
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.c.drafts,
    builder: (context, _) {
      final c = widget.c, d = c.drafts.story;
      if (!d.working && text.text != d.text) {
        text.value = TextEditingValue(
          text: d.text,
          selection: TextSelection.collapsed(offset: d.text.length),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'A moment worth sharing.',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Here for 24 hours. Shared on your terms.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in [
                ('text', 'Text', Icons.notes_rounded),
                ('photo', 'Photo', Icons.photo_outlined),
                ('video', 'Video', Icons.videocam_outlined),
              ])
                ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(v.$3, size: 19),
                      const SizedBox(width: 6),
                      Text(v.$2),
                    ],
                  ),
                  selected: d.kind == v.$1,
                  onSelected: d.locked || d.working
                      ? null
                      : (_) {
                          if (d.kind != v.$1) {
                            d.file = null;
                          }
                          d.kind = v.$1;
                          c.drafts.changed();
                        },
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (d.kind == 'text')
            Container(
              decoration: BoxDecoration(
                gradient: NearbyDesign.story,
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.all(20),
              child: TextField(
                controller: text,
                readOnly: d.locked,
                maxLines: 4,
                maxLength: 500,
                style: const TextStyle(
                  fontSize: 23,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                cursorColor: Colors.white,
                decoration: const InputDecoration(
                  hintText: 'What’s on your mind?',
                  hintStyle: TextStyle(color: Colors.white70),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterStyle: TextStyle(color: Colors.white70),
                  labelText: 'Your Story',
                  labelStyle: TextStyle(color: Colors.white70),
                ),
              ),
            )
          else if (d.file != null) ...[
            SizedBox(
              height: (MediaQuery.sizeOf(context).height * .28).clamp(180, 300),
              child: LocalPreview(d.file!, d.kind, key: ValueKey(d.file!.path)),
            ),
            TextButton.icon(
              onPressed: d.locked ? null : () => c.drafts.pick('story', d.kind),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose another file'),
            ),
          ] else
            InkWell(
              onTap: () => c.drafts.pick('story', d.kind),
              borderRadius: BorderRadius.circular(22),
              child: Container(
                height: 250,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      d.kind == 'photo'
                          ? Icons.add_photo_alternate_outlined
                          : Icons.video_library_outlined,
                      size: 46,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      d.kind == 'photo' ? 'Choose photo' : 'Choose short video',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      d.kind == 'photo'
                          ? 'JPG, PNG or WebP · up to 8 MB'
                          : 'Up to 15 seconds · 25 MB',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          DropdownButtonFormField<String>(
            key: ValueKey(d.clientId),
            initialValue: d.audience,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Share with',
              prefixIcon: Icon(Icons.people_outline_rounded),
            ),
            items: const [
              DropdownMenuItem(value: 'friends', child: Text('Friends')),
              DropdownMenuItem(value: 'nearby', child: Text('Nearby')),
            ],
            onChanged: d.locked || d.working
                ? null
                : (v) {
                    d.audience = v ?? 'friends';
                    c.drafts.changed();
                  },
          ),
          if (d.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                d.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (d.working) ...[
            const SizedBox(height: 18),
            LinearProgressIndicator(
              value: d.progress == null || d.progress == 1 ? null : d.progress,
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text('${d.phase}…', textAlign: TextAlign.center),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed:
                c.busy || d.working || (d.kind != 'text' && d.file == null)
                ? null
                : () => c.run(() async {
                    final audience = d.audience;
                    await c.drafts.share();
                    text.clear();
                    c.notice = 'Story shared with $audience.';
                    await c.refresh();
                  }),
            icon: const Icon(Icons.arrow_upward_rounded),
            label: Text(d.locked ? 'Retry sharing' : 'Share Story'),
          ),
          if (d.file != null || d.text.isNotEmpty || d.locked)
            ConfirmAction(
              label: 'Discard draft',
              explanation: 'Discard this draft and remove any Story created by this attempt?',
              action: () => c.run(() async {
                await c.drafts.discard();
                text.clear();
                await c.refresh();
              }),
            ),
          const SizedBox(height: 12),
          Text(
            'Friends can capture your Stories where supported. iPhone screenshots and external cameras can’t be prevented.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    },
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
    this.onClose,
  });
  final AppController c;
  final String id;
  final CapturePort? capture;
  final VoidCallback? onNext, onPrevious, onClose;
  @override
  State<StoryViewer> createState() => _StoryViewerState();
}

class _StoryViewerState extends State<StoryViewer>
    with SingleTickerProviderStateMixin {
  late final viewer = StoryController(
    widget.c.backend,
    widget.capture ?? DeviceCapture(),
  );
  late final AnimationController progress =
      AnimationController(vsync: this, duration: const Duration(seconds: 8))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            if (widget.onNext != null) {
              widget.onNext!();
            } else {
              progress.stop();
            }
          }
        });
  final reply = TextEditingController();
  int revision = 0;
  String? clientId;
  bool holding = false, paused = false;
  @override
  void initState() {
    super.initState();
    revision = widget.c.authorizationRevision;
    widget.c.addListener(invalidated);
    viewer.addListener(viewChanged);
    unawaited(viewer.open(widget.id));
  }

  void viewChanged() {
    if (viewer.story != null && !paused && !holding) {
      widget.c.viewedStories.add(widget.id);
      progress.duration = Duration(
        seconds: viewer.story!['kind'] == 'video' ? 15 : 8,
      );
      if (!progress.isAnimating && progress.value < 1) progress.forward();
    } else {
      progress.stop();
    }
  }

  void invalidated() {
    unawaited(
      viewer.setInhibited(
        widget.c.busy ||
            !widget.c.foreground ||
            widget.c.stage != AppStage.ready,
      ),
    );
    if (revision != widget.c.authorizationRevision) {
      revision = widget.c.authorizationRevision;
      viewer.obscure();
      if (!widget.c.busy) unawaited(viewer.validate());
    }
  }

  void hold(bool value) {
    setState(() => holding = value);
    if (value) {
      progress.stop();
    } else if (!paused && viewer.story != null) {
      progress.forward();
    }
  }

  @override
  void dispose() {
    widget.c.removeListener(invalidated);
    viewer.removeListener(viewChanged);
    reply.dispose();
    progress.dispose();
    viewer.dispose();
    super.dispose();
  }

  Future<void> menu(Json s) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s['author']['id'] == widget.c.backend.userId)
              ConfirmAction(
                label: 'Delete Story',
                explanation:
                    'This Story becomes unavailable immediately. Delete it?',
                action: () async {
                  Navigator.pop(context);
                  await widget.c.mutate('delete_story', {
                    'story_id': widget.id,
                  });
                  widget.onClose?.call();
                },
              )
            else ...[
              ReportAction(widget.c, 'story', widget.id),
              BlockAction(widget.c, s['author']['id'] as String),
            ],
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: viewer,
    builder: (context, _) {
      final s = viewer.story;
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 3),
                child: AnimatedBuilder(
                  animation: progress,
                  builder: (context, _) => LinearProgressIndicator(
                    value: progress.value,
                    minHeight: 3,
                    backgroundColor: Colors.white24,
                    color: Colors.white,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    if (s != null) ...[
                      SocialAvatar(
                        backend: widget.c.backend,
                        assetId: s['author']['avatar_id'] as String?,
                        name: s['author']['display_name'] as String? ?? '',
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s['author']['display_name'] as String,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              relativeTime(
                                s['published_at'] ??
                                    DateTime.tryParse(
                                          s['expires_at'] as String? ?? '',
                                        )
                                        ?.subtract(const Duration(hours: 24))
                                        .toIso8601String(),
                              ),
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: paused ? 'Resume Story' : 'Pause Story',
                        onPressed: () {
                          setState(() => paused = !paused);
                          if (paused) {
                            progress.stop();
                          } else {
                            progress.forward();
                          }
                        },
                        icon: Icon(
                          paused ? Icons.play_arrow : Icons.pause,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Story options',
                        onPressed: () => menu(s),
                        icon: const Icon(Icons.more_horiz, color: Colors.white),
                      ),
                    ] else
                      const Spacer(),
                    IconButton(
                      tooltip: 'Close Story',
                      onPressed:
                          widget.onClose ?? () => Navigator.maybePop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: s == null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.shield_outlined,
                              color: Colors.white,
                              size: 40,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              viewer.error ?? 'Verifying Story access…',
                              style: const TextStyle(color: Colors.white),
                            ),
                            TextButton(
                              onPressed: viewer.validate,
                              child: const Text('Retry Story'),
                            ),
                          ],
                        ),
                      )
                    : GestureDetector(
                        onLongPressStart: (_) => hold(true),
                        onLongPressEnd: (_) => hold(false),
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) > 200) {
                            widget.onClose?.call();
                          }
                        },
                        onTapUp: (d) {
                          if (d.localPosition.dx <
                              MediaQuery.sizeOf(context).width * .35) {
                            widget.onPrevious?.call();
                          } else {
                            widget.onNext?.call();
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            gradient: s['body'] != null
                                ? NearbyDesign.story
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: s['asset_id'] != null
                              ? ProtectedMedia(
                                  widget.c.backend,
                                  s['asset_id'] as String,
                                  s['kind'] as String,
                                  key: ValueKey(s['asset_id']),
                                  paused: paused || holding,
                                )
                              : SingleChildScrollView(
                                  padding: const EdgeInsets.all(32),
                                  child: Text(
                                    s['body'] as String? ?? '',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 30,
                                      height: 1.35,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
              ),
              if (s != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                  child: s['author']['id'] == widget.c.backend.userId
                      ? const Text(
                          'Your Story',
                          style: TextStyle(color: Colors.white70),
                        )
                      : Row(
                          children: [
                            if (s['conversation_id'] != null)
                              Expanded(
                                child: TextField(
                                  controller: reply,
                                  maxLength: 2000,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: const InputDecoration(
                                    hintText: 'Send a reply…',
                                    hintStyle: TextStyle(color: Colors.white60),
                                    fillColor: Color(0xFF1E1E1E),
                                    counterText: '',
                                  ),
                                ),
                              ),
                            if (s['conversation_id'] == null)
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: widget.c.busy
                                      ? null
                                      : () => sendReply(s),
                                  child: const Text(
                                    'Request chat',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              )
                            else
                              IconButton(
                                tooltip: 'Send reply',
                                onPressed: widget.c.busy
                                    ? null
                                    : () => sendReply(s),
                                icon: const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                ),
            ],
          ),
        ),
      );
    },
  );
  Future<void> sendReply(Json s) => widget.c.run(() async {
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
    widget.c.notice = s['conversation_id'] == null
        ? 'Chat request sent.'
        : 'Reply sent.';
    await widget.c.refresh();
  });
}
