import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/api_panel.dart';
import '../../core/secure_surface.dart';
import '../stories/protected_media.dart';

class ConfirmAction extends StatefulWidget {
  const ConfirmAction({
    super.key,
    required this.label,
    required this.explanation,
    required this.action,
  });
  final String label, explanation;
  final Future<void> Function() action;
  @override
  State<ConfirmAction> createState() => _ConfirmActionState();
}

class _ConfirmActionState extends State<ConfirmAction> {
  bool confirming = false;
  @override
  Widget build(BuildContext context) => confirming
      ? Column(
          children: [
            Text(widget.explanation),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () async {
                    setState(() => confirming = false);
                    await widget.action();
                  },
                  child: Text('Confirm ${widget.label.toLowerCase()}'),
                ),
                TextButton(
                  onPressed: () => setState(() => confirming = false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        )
      : TextButton(
          onPressed: () => setState(() => confirming = true),
          child: Text(widget.label),
        );
}

class BlockAction extends StatelessWidget {
  const BlockAction(this.c, this.target, {super.key});
  final AppController c;
  final String target;
  @override
  Widget build(BuildContext context) => ConfirmAction(
    label: 'Block',
    explanation: 'You will no longer see each other. Requests and friendship end, and old chat access closes. Unblocking needs fresh consent.',
    action: () => c.mutate('block_user', {'target': target}),
  );
}

class ReportAction extends StatefulWidget {
  const ReportAction(this.c, this.kind, this.target, {super.key});
  final AppController c;
  final String kind, target;
  @override
  State<ReportAction> createState() => _ReportActionState();
}

class _ReportActionState extends State<ReportAction> {
  bool open = false;
  String reason = 'harassment';
  final comment = TextEditingController();
  @override
  void dispose() {
    comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !open
      ? TextButton(
          onPressed: () => setState(() => open = true),
          child: const Text('Report'),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Only the reported item goes to the restricted moderation queue. Your identity is not shared with the person reported.',
            ),
            DropdownButtonFormField<String>(
              initialValue: reason,
              items: [
                for (final v in [
                  'harassment',
                  'privacy',
                  'threat',
                  'spam',
                  'other',
                ])
                  DropdownMenuItem(value: v, child: Text(v)),
              ],
              onChanged: (v) => setState(() => reason = v ?? 'other'),
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
            TextField(
              controller: comment,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Additional context (optional)',
              ),
            ),
            FilledButton(
              onPressed: widget.c.busy
                  ? null
                  : () => widget.c.run(() async {
                      final receipt = await widget.c.backend.call(
                        'report_item',
                        {
                          'kind': widget.kind,
                          'target_id': widget.target,
                          'reason': reason,
                          'comment': comment.text,
                        },
                      );
                      if (mounted) setState(() => open = false);
                      widget.c.notice =
                          'Report received: ${receipt['receipt']}';
                    }),
              child: const Text('Submit report'),
            ),
            TextButton(
              onPressed: () => setState(() => open = false),
              child: const Text('Cancel report'),
            ),
          ],
        );
}

class SafetyAccountPanel extends StatefulWidget {
  const SafetyAccountPanel(this.c, {super.key});
  final AppController c;
  @override
  State<SafetyAccountPanel> createState() => _SafetyAccountPanelState();
}

class _SafetyAccountPanelState extends State<SafetyAccountPanel> {
  final email = TextEditingController(), password = TextEditingController();
  final recoveryCode = TextEditingController();
  bool recovering = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    recoveryCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      Text(
        'Account access and deletion',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const Text(
        'These controls work with location denied. Sign in again within five minutes before requesting deletion. Deletion hides your account immediately, ends sessions, and queues removal of your personal media and account data. Chats involving this account are removed during cleanup.',
      ),
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(
          labelText: 'Your email for secure sign-in',
        ),
      ),
      TextField(
        controller: password,
        obscureText: true,
        decoration: const InputDecoration(labelText: 'Password'),
      ),
      OutlinedButton(
        onPressed: widget.c.busy
            ? null
            : () => widget.c.run(() async {
                await widget.c.backend.signIn(email.text, password.text);
                password.clear();
                widget.c.notice =
                    'Signed in securely. You can now confirm deletion.';
              }),
        child: const Text('Sign in securely again'),
      ),
      TextButton(
        onPressed: widget.c.busy
            ? null
            : () => widget.c.run(() async {
                await widget.c.backend.recover(email.text);
                if (mounted) setState(() => recovering = true);
                widget.c.notice = 'If eligible, a recovery code will arrive in your email inbox.';
              }),
        child: const Text('Recover access by email'),
      ),
      if (recovering) ...[
        TextField(
          controller: recoveryCode,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Recovery email code'),
        ),
        OutlinedButton(
          onPressed: widget.c.busy
              ? null
              : () => widget.c.run(() async {
                  await widget.c.backend.verify(
                    email.text,
                    recoveryCode.text,
                    recovery: true,
                  );
                  recoveryCode.clear();
                  password.clear();
                  widget.c.notice = 'Identity verified. Confirm deletion here, or close Help to choose a new password.';
                }),
          child: const Text('Verify recovery code'),
        ),
      ],
      if (widget.c.backend.userId != null)
        ConfirmAction(
          label: 'Delete account',
          explanation: 'Permanently remove this pilot account, its personal media and associated chats? This cannot be undone.',
          action: widget.c.deleteAccount,
        ),
      const Text(
        'Safety support: submit an in-app report for the local pilot operator. A real safety contact and response process must be assigned before real participants join.',
      ),
    ],
  );
}

class ModerationView extends StatelessWidget {
  const ModerationView(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => ApiPanel(
    c: c,
    operation: 'moderator_status',
    builder: (status) => status['moderator'] != true
        ? const SizedBox.shrink()
        : SecureSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Restricted report queue',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                ApiPanel(
                  c: c,
                  operation: 'list_reports',
                  builder: (data) => Column(
                    children: [
                      if ((data['items'] as List? ?? []).isEmpty)
                        const Text('No reports awaiting review.'),
                      for (final r in data['items'] as List? ?? [])
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '${r['kind']} · ${r['reason']} · ${r['state']}',
                                ),
                                Text(
                                  r['content'] as String? ?? 'No text snapshot',
                                ),
                                Text(r['comment'] as String? ?? ''),
                                if (r['asset_id'] != null)
                                  ProtectedMedia(
                                    c.backend,
                                    r['asset_id'] as String,
                                    r['media_kind'] as String,
                                    thumbnail: true,
                                  ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    for (final action in [
                                      'review',
                                      'resolve',
                                      'remove',
                                      'suspend',
                                    ])
                                      TextButton(
                                        onPressed: c.busy
                                            ? null
                                            : () =>
                                                  c.mutate('moderate_report', {
                                                    'report_id': r['id'],
                                                    'action': action,
                                                  }),
                                        child: Text(action),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
  );
}
