import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/backend.dart';
import '../../core/design.dart';
import '../safety/safety_view.dart';

class InboxView extends StatelessWidget {
  const InboxView(
    this.c, {
    super.key,
    required this.openChat,
    required this.openProfile,
  });
  final AppController c;
  final void Function(String) openChat, openProfile;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      Text(
        'Good conversations\nstart with a hello.',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 20),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Chats'),
            selected: !c.inboxRequests,
            onSelected: (_) {
              c.inboxRequests = false;
              c.changed();
            },
          ),
          ChoiceChip(
            label: const Text('Requests'),
            selected: c.inboxRequests,
            onSelected: (_) {
              c.inboxRequests = true;
              c.changed();
            },
          ),
        ],
      ),
      const SizedBox(height: 16),
      ApiPanel(
        c: c,
        operation: 'list_inbox',
        args: {'kind': c.inboxRequests ? 'requests' : 'chats'},
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              EmptyState(
                c.inboxRequests
                    ? Icons.mark_chat_unread_outlined
                    : Icons.chat_bubble_outline_rounded,
                c.inboxRequests
                    ? 'No requests waiting'
                    : 'Your inbox starts here',
                c.inboxRequests
                    ? 'You decide who can start a conversation.'
                    : 'Meet someone nearby and request a chat.',
              ),
            for (final r in data['items'] as List? ?? [])
              Column(
                children: [
                  ListTile(
                    leading: SocialAvatar(
                      backend: c.backend,
                      assetId: r['profile']['avatar_id'] as String?,
                      name: r['profile']['display_name'] as String? ?? '',
                      size: 52,
                    ),
                    title: Text(
                      r['profile']['display_name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      c.inboxRequests
                          ? (r['sender'] == c.backend.userId
                                ? 'Request sent'
                                : 'Would like to chat')
                          : 'Open your conversation',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => c.inboxRequests
                        ? openProfile(r['profile']['id'] as String)
                        : openChat(r['id'] as String),
                  ),
                  if (c.inboxRequests)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          if (r['recipient'] == c.backend.userId) ...[
                            FilledButton(
                              onPressed: c.busy
                                  ? null
                                  : () => c.mutate('respond_chat', {
                                      'request_id': r['id'],
                                      'action': 'accept',
                                    }),
                              child: const Text('Accept chat'),
                            ),
                            OutlinedButton(
                              onPressed: c.busy
                                  ? null
                                  : () => c.mutate('respond_chat', {
                                      'request_id': r['id'],
                                      'action': 'decline',
                                    }),
                              child: const Text('Decline'),
                            ),
                          ] else
                            TextButton(
                              onPressed: c.busy
                                  ? null
                                  : () => c.mutate('respond_chat', {
                                      'request_id': r['id'],
                                      'action': 'cancel',
                                    }),
                              child: const Text('Cancel request'),
                            ),
                          IconButton(
                            tooltip: 'Request options',
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (context) => SafeArea(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      BlockAction(
                                        c,
                                        r['profile']['id'] as String,
                                      ),
                                      ReportAction(
                                        c,
                                        'request',
                                        r['id'] as String,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.more_horiz),
                          ),
                        ],
                      ),
                    ),
                  const Divider(),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

class ChatView extends StatefulWidget {
  const ChatView(this.c, this.id, {super.key, this.openProfile});
  final AppController c;
  final String id;
  final void Function(String)? openProfile;
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  late final owner = widget.c.backend.userId;
  late final draft = widget.c.messageDrafts.putIfAbsent(widget.id, () => {});
  late final body = TextEditingController(text: draft['text'] as String? ?? '');
  final scroll = ScrollController();
  int lastCount = -1;
  @override
  void initState() {
    super.initState();
    body.addListener(() {
      if (owner == widget.c.backend.userId && widget.c.drafts.owner == owner) {
        draft['text'] = body.text;
      }
    });
  }

  @override
  void dispose() {
    body.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> send() => widget.c.run(() async {
    if (body.text.trim().isEmpty && draft['retryBody'] == null) return;
    draft['retryId'] ??= const Uuid().v4();
    draft['retryBody'] ??= body.text;
    draft['failed'] = false;
    setState(() {});
    try {
      await widget.c.backend.call('send_message', {
        'conversation_id': widget.id,
        'client_id': draft['retryId'],
        'body': draft['retryBody'],
      });
      if (!mounted || owner != widget.c.backend.userId) return;
      draft.clear();
      body.clear();
      setState(() {});
      await widget.c.refresh();
    } catch (_) {
      if (mounted && owner == widget.c.backend.userId) {
        setState(() => draft['failed'] = true);
      }
      rethrow;
    }
  });
  Future<void> menu(Json p) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.openProfile != null)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('Profile and friendship'),
                onTap: () {
                  Navigator.pop(context);
                  widget.openProfile!(p['id'] as String);
                },
              ),
            BlockAction(widget.c, p['id'] as String),
            ReportAction(widget.c, 'profile', p['id'] as String),
          ],
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => ApiPanel(
    c: widget.c,
    operation: 'list_messages',
    args: {'conversation_id': widget.id},
    fill: true,
    builder: (data) {
      final items = data['items'] as List? ?? [],
          p = Map<String, dynamic>.from(data['profile'] as Map? ?? {});
      final nearEnd = !scroll.hasClients || scroll.position.extentAfter < 140;
      if (lastCount != items.length && nearEnd) {
        lastCount = items.length;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && scroll.hasClients) {
            scroll.animateTo(
              scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
            );
          }
        });
      }
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                SocialAvatar(
                  backend: widget.c.backend,
                  assetId: p['avatar_id'] as String?,
                  name: p['display_name'] as String? ?? '',
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    p['display_name'] as String? ?? 'Private chat',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (p['id'] != null)
                  IconButton(
                    tooltip: 'Conversation options',
                    onPressed: () => menu(p),
                    icon: const Icon(Icons.more_horiz),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (items.isEmpty)
                  const EmptyState(
                    Icons.waving_hand_outlined,
                    'You’re connected. Say hello.',
                    'Share only what you choose.',
                  ),
                for (final m in items)
                  bubble(Map<String, dynamic>.from(m as Map)),
                if (draft['retryId'] != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            draft['retryBody'] as String? ?? '',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          Text(
                            draft['failed'] == true ? 'Not sent' : 'Sending…',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (draft['failed'] == true)
                            TextButton(
                              onPressed: widget.c.busy ? null : send,
                              child: const Text('Retry same message'),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: body,
                      maxLength: 2000,
                      maxLines: 5,
                      minLines: 1,
                      readOnly: draft['retryId'] != null,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Message…',
                        labelText: 'Message',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: draft['retryId'] == null
                        ? 'Send message'
                        : 'Retry same message',
                    onPressed: widget.c.busy ? null : send,
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  if (draft['retryId'] != null)
                    IconButton(
                      tooltip: 'Discard retry',
                      onPressed: widget.c.busy
                          ? null
                          : () {
                              draft.remove('retryId');
                              draft.remove('retryBody');
                              draft.remove('failed');
                              setState(() {});
                            },
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
  Widget bubble(Json m) {
    final own = m['sender'] == widget.c.backend.userId,
        cs = Theme.of(context).colorScheme;
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ReportAction(widget.c, 'message', m['id'] as String),
            ),
          ),
        ),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .76,
          ),
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            color: own ? cs.primary : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(19),
              topRight: const Radius.circular(19),
              bottomLeft: Radius.circular(own ? 19 : 5),
              bottomRight: Radius.circular(own ? 5 : 19),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m['story'] != null)
                Text(
                  m['story']['available'] == true
                      ? 'Reply to a Story'
                      : 'Story unavailable',
                  style: TextStyle(
                    fontSize: 11,
                    color: own ? cs.onPrimary : cs.onSurfaceVariant,
                  ),
                ),
              SelectableText(
                m['body'] as String,
                style: TextStyle(
                  color: own ? cs.onPrimary : cs.onSurface,
                  height: 1.4,
                ),
              ),
              if (m['created_at'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    relativeTime(m['created_at']),
                    style: TextStyle(
                      fontSize: 10,
                      color: own
                          ? cs.onPrimary.withValues(alpha: .75)
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PairProfile extends StatelessWidget {
  const PairProfile(this.c, this.target, {super.key, required this.openChat});
  final AppController c;
  final String target;
  final void Function(String) openChat;
  @override
  Widget build(BuildContext context) => ApiPanel(
    c: c,
    operation: 'get_profile_card',
    args: {'target': target},
    builder: (p) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SocialAvatar(
            backend: c.backend,
            assetId: p['avatar_id'] as String?,
            name: p['display_name'] as String? ?? '',
            size: 96,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          p['display_name'] as String? ?? '',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(p['bio'] as String? ?? '', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final interest in p['interests'] as List? ?? [])
              Chip(label: Text('$interest')),
          ],
        ),
        const SizedBox(height: 24),
        if (p['conversation_id'] != null) ...[
          FilledButton(
            onPressed: () => openChat(p['conversation_id'] as String),
            child: const Text('Open accepted chat'),
          ),
          if (p['friendship'] == true)
            ConfirmAction(
              label: 'Unfriend',
              explanation: 'Friend privileges and Friends Stories end immediately. Your accepted chat stays open.',
              action: () => c.mutate('unfriend', {'target': target}),
            )
          else if (p['friend_request'] == null)
            OutlinedButton(
              onPressed: c.busy
                  ? null
                  : () => c.mutate('request_friend', {'target': target}),
              child: const Text('Request friendship'),
            )
          else
            RequestFriendActions(
              c,
              Map<String, dynamic>.from(p['friend_request'] as Map),
            ),
        ] else if (p['chat_request'] == null)
          FilledButton(
            onPressed: c.busy
                ? null
                : () => c.mutate('request_chat', {'target': target}),
            child: const Text('Request chat'),
          )
        else
          const Text(
            'Chat request pending. A composer appears after acceptance.',
          ),
        const SizedBox(height: 20),
        BlockAction(c, target),
        ReportAction(c, 'profile', target),
      ],
    ),
  );
}

class RequestFriendActions extends StatelessWidget {
  const RequestFriendActions(this.c, this.request, {super.key});
  final AppController c;
  final Json request;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      if (request['recipient'] == c.backend.userId) ...[
        FilledButton(
          onPressed: c.busy
              ? null
              : () => c.mutate('respond_friend', {
                  'request_id': request['id'],
                  'action': 'accept',
                }),
          child: const Text('Accept friendship'),
        ),
        OutlinedButton(
          onPressed: c.busy
              ? null
              : () => c.mutate('respond_friend', {
                  'request_id': request['id'],
                  'action': 'decline',
                }),
          child: const Text('Decline friendship'),
        ),
      ] else
        OutlinedButton(
          onPressed: c.busy
              ? null
              : () => c.mutate('respond_friend', {
                  'request_id': request['id'],
                  'action': 'cancel',
                }),
          child: const Text('Cancel friend request'),
        ),
    ],
  );
}
