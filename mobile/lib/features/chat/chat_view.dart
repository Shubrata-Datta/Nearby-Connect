import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/backend.dart';
import '../safety/safety_view.dart';
import '../stories/protected_media.dart';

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
      Text('Requests', style: Theme.of(context).textTheme.headlineSmall),
      ApiPanel(
        c: c,
        operation: 'list_inbox',
        args: const {'kind': 'requests'},
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              const Text(
                'No pending chat requests. Requests contain no unsolicited messages.',
              ),
            for (final r in data['items'] as List? ?? [])
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      ListTile(
                        title: Text(r['profile']['display_name'] as String),
                        subtitle: Text(
                          r['sender'] == c.backend.userId
                              ? 'Request sent'
                              : 'Wants to chat',
                        ),
                        onTap: () => openProfile(r['profile']['id'] as String),
                      ),
                      Wrap(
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
                            OutlinedButton(
                              onPressed: c.busy
                                  ? null
                                  : () => c.mutate('respond_chat', {
                                      'request_id': r['id'],
                                      'action': 'cancel',
                                    }),
                              child: const Text('Cancel request'),
                            ),
                          BlockAction(c, r['profile']['id'] as String),
                          ReportAction(c, 'request', r['id'] as String),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      Text('Chats', style: Theme.of(context).textTheme.headlineSmall),
      const Text('Chat acceptance does not make you friends.'),
      ApiPanel(
        c: c,
        operation: 'list_inbox',
        args: const {'kind': 'chats'},
        builder: (data) => Column(
          children: [
            if ((data['items'] as List? ?? []).isEmpty)
              const Text('No accepted chats yet.'),
            for (final r in data['items'] as List? ?? [])
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: Text(r['profile']['display_name'] as String),
                onTap: () => openChat(r['id'] as String),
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
  final body = TextEditingController();
  String? retryId, retryBody;
  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  Future<void> send() => widget.c.run(() async {
    if (body.text.trim().isEmpty && retryBody == null) return;
    retryId ??= const Uuid().v4();
    retryBody ??= body.text;
    setState(() {});
    await widget.c.backend.call('send_message', {
      'conversation_id': widget.id,
      'client_id': retryId,
      'body': retryBody,
    });
    if (!mounted) return;
    setState(() {
      retryId = null;
      retryBody = null;
      body.clear();
    });
    await widget.c.refresh();
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Private chat', style: Theme.of(context).textTheme.headlineSmall),
      const Text(
        'Share only what you choose. Links have no automatic previews.',
      ),
      ApiPanel(
        c: widget.c,
        operation: 'list_messages',
        args: {'conversation_id': widget.id},
        builder: (data) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data['profile'] != null) ...[
              Text(data['profile']['display_name'] as String),
              if (widget.openProfile != null)
                TextButton(
                  onPressed: () =>
                      widget.openProfile!(data['profile']['id'] as String),
                  child: const Text('Profile and friendship'),
                ),
              BlockAction(widget.c, data['profile']['id'] as String),
              ReportAction(
                widget.c,
                'profile',
                data['profile']['id'] as String,
              ),
            ],
            for (final m in data['items'] as List? ?? [])
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m['sender'] == widget.c.backend.userId
                            ? 'You'
                            : 'Chat partner',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      SelectableText(m['body'] as String),
                      if (m['story'] != null)
                        Text(
                          m['story']['available'] == true
                              ? 'Reply to a Story'
                              : 'Story unavailable',
                        ),
                      ReportAction(widget.c, 'message', m['id'] as String),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      TextField(
        controller: body,
        maxLength: 2000,
        maxLines: 4,
        minLines: 1,
        readOnly: retryId != null,
        decoration: const InputDecoration(labelText: 'Message'),
      ),
      FilledButton(
        onPressed: widget.c.busy ? null : send,
        child: Text(retryId == null ? 'Send message' : 'Retry same message'),
      ),
      if (retryId != null)
        TextButton(
          onPressed: () => setState(() {
            retryId = null;
            retryBody = null;
          }),
          child: const Text('Discard retry'),
        ),
    ],
  );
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
        Text(
          p['display_name'] as String? ?? '',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(p['bio'] as String? ?? ''),
        Text((p['interests'] as List? ?? []).join(', ')),
        if (p['avatar_id'] != null)
          SizedBox(
            height: 96,
            child: ProtectedMedia(
              c.backend,
              p['avatar_id'] as String,
              'photo',
              thumbnail: true,
            ),
          ),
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
        const Text('Only confirmed friends have friend privileges.'),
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
