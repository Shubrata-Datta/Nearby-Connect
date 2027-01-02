import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/controller.dart';
import '../../core/design.dart';
import '../../core/appearance.dart';
import '../../core/api_panel.dart';
import '../account/account_view.dart';
import 'avatar_editor.dart';

Future<void> confirmLogout(BuildContext context, AppController c) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Log out of Nearby?'),
      content: const Text(
        'You’ll go invisible and your private drafts will be cleared.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Log out'),
        ),
      ],
    ),
  );
  if (confirmed == true) await c.signOut();
}

class ProfileView extends StatelessWidget {
  const ProfileView(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) {
    final p = c.me ?? {};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Center(
          child: SocialAvatar(
            backend: c.backend,
            assetId: p['avatar_id'] as String?,
            name: p['display_name'] as String? ?? '',
            size: 98,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          p['display_name'] as String? ?? '',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if ((p['bio'] as String? ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(p['bio'] as String, textAlign: TextAlign.center),
          ),
        if ((p['interests'] as List? ?? []).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final interest in p['interests'] as List)
                  Chip(
                    label: Text(interest.toString()),
                    side: BorderSide.none,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: () => c.openPage('edit'),
          child: const Text('Edit profile'),
        ),
        const SizedBox(height: 24),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.people_outline_rounded),
          title: const Text('Friends'),
          subtitle: const Text('Your people and friend requests'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => c.openPage('friends'),
        ),
        ListTile(
          leading: const Icon(Icons.auto_stories_outlined),
          title: const Text('Your Stories'),
          subtitle: const Text('View and manage what you’ve shared'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => c.openPage('ownStories'),
        ),
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: const Text('Settings'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => c.openPage('settings'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: c.busy ? null : () => confirmLogout(context, c),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Log out'),
        ),
      ],
    );
  }
}

class EditProfileView extends StatelessWidget {
  const EditProfileView(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [AvatarEditor(c), const SizedBox(height: 24), ProfileForm(c)],
  );
}

class SettingsView extends StatelessWidget {
  const SettingsView(this.c, this.appearance, {super.key});
  final AppController c;
  final Appearance appearance;
  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, String page) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => c.openPage(page),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Account'),
        row(Icons.person_outline, 'Edit profile', 'edit'),
        row(Icons.lock_outline, 'Change password', 'password'),
        row(Icons.key_outlined, 'Account recovery', 'accountAccess'),
        const SectionTitle('Privacy'),
        row(Icons.visibility_outlined, 'Visibility controls', 'visibility'),
        row(Icons.block_outlined, 'Blocked users', 'blocks'),
        const SectionTitle('Appearance'),
        AnimatedBuilder(
          animation: appearance,
          builder: (context, _) => Column(
            children: [
              for (final option in [
                (ThemeMode.light, 'Light', Icons.light_mode_outlined),
                (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
                (
                  ThemeMode.system,
                  'System',
                  Icons.settings_brightness_outlined,
                ),
              ])
                ListTile(
                  leading: Icon(option.$3),
                  title: Text(option.$2),
                  trailing: appearance.mode == option.$1
                      ? Icon(
                          Icons.check_circle,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () => appearance.set(option.$1),
                ),
            ],
          ),
        ),
        const SectionTitle('Safety'),
        row(Icons.feedback_outlined, 'Report a problem', 'problem'),
        row(
          Icons.favorite_border_rounded,
          'Community guidelines',
          'guidelines',
        ),
        row(Icons.shield_outlined, 'Privacy information', 'privacy'),
        const SectionTitle('Account actions'),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Log out'),
          onTap: c.busy ? null : () => confirmLogout(context, c),
        ),
        row(Icons.person_remove_outlined, 'Delete account', 'accountAccess'),
        const SizedBox(height: 28),
        Text(
          'NEARBY CONNECT · PRIVATE PILOT',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ],
    );
  }
}

class BlockedView extends StatelessWidget {
  const BlockedView(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => ApiPanel(
    c: c,
    operation: 'list_blocks',
    builder: (data) => Column(
      children: [
        if ((data['items'] as List? ?? []).isEmpty)
          const EmptyState(
            Icons.block_outlined,
            'No blocked people',
            'People you block will appear here.',
          ),
        for (final p in data['items'] as List? ?? [])
          ListTile(
            leading: SocialAvatar(name: p['display_name'] as String? ?? ''),
            title: Text(p['display_name'] as String? ?? ''),
            trailing: TextButton(
              onPressed: () => c.mutate('unblock_user', {'target': p['id']}),
              child: const Text('Unblock'),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'Unblocking doesn’t restore previous chats or friendships.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

class PasswordView extends StatefulWidget {
  const PasswordView(this.c, {super.key});
  final AppController c;
  @override
  State<PasswordView> createState() => _PasswordViewState();
}

class _PasswordViewState extends State<PasswordView> {
  final email = TextEditingController(),
      old = TextEditingController(),
      next = TextEditingController();
  bool show = false;
  @override
  void dispose() {
    email.dispose();
    old.dispose();
    next.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Keep your account yours.',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 20),
      TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(labelText: 'Email'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: old,
        obscureText: !show,
        decoration: const InputDecoration(labelText: 'Current password'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: next,
        obscureText: !show,
        decoration: InputDecoration(
          labelText: 'New password',
          helperText: 'At least 12 characters',
          suffixIcon: IconButton(
            tooltip: 'Show passwords',
            onPressed: () => setState(() => show = !show),
            icon: Icon(
              show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            ),
          ),
        ),
      ),
      const SizedBox(height: 22),
      FilledButton(
        onPressed: widget.c.busy
            ? null
            : () => widget.c.run(() async {
                final e = email.text, o = old.text, n = next.text;
                if (n.length < 12) {
                  widget.c.notice =
                      'Choose a password with at least 12 characters.';
                  return;
                }
                await widget.c.backend.signIn(e, o);
                await widget.c.backend.password(n);
                old.clear();
                next.clear();
                widget.c.notice = 'Password updated.';
              }),
        child: const Text('Save new password'),
      ),
    ],
  );
}

class ProblemView extends StatefulWidget {
  const ProblemView({super.key});
  @override
  State<ProblemView> createState() => _ProblemViewState();
}

class _ProblemViewState extends State<ProblemView> {
  final description = TextEditingController();
  bool copied = false;
  @override
  void dispose() {
    description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Help us make Nearby better.',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 12),
      const Text(
        'Describe what happened, then copy the report to share with your pilot organizer. Nothing is sent automatically. For unsafe content, use Report on that profile, Story or message.',
      ),
      const SizedBox(height: 20),
      TextField(
        controller: description,
        maxLines: 6,
        maxLength: 1500,
        onChanged: (_) => setState(() => copied = false),
        decoration: const InputDecoration(labelText: 'What went wrong?'),
      ),
      FilledButton.icon(
        onPressed: description.text.trim().isEmpty
            ? null
            : () async {
                await Clipboard.setData(
                  ClipboardData(
                    text:
                        'Nearby Connect pilot app issue\n${description.text.trim()}',
                  ),
                );
                if (mounted) setState(() => copied = true);
              },
        icon: Icon(copied ? Icons.check : Icons.copy_outlined),
        label: Text(copied ? 'Report copied' : 'Copy report'),
      ),
    ],
  );
}

class InfoView extends StatelessWidget {
  const InfoView(this.privacy, {super.key});
  final bool privacy;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        privacy ? Icons.shield_outlined : Icons.favorite_border_rounded,
        size: 44,
        color: Theme.of(context).colorScheme.primary,
      ),
      const SizedBox(height: 20),
      Text(
        privacy
            ? 'You choose what to share.'
            : 'A little kindness goes a long way.',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 18),
      Text(
        privacy
            ? 'Location is used in the foreground for discovery within about 500 metres. Your exact position is never shown. You start invisible, and visibility ends when your timer runs out. We don’t keep a movement trail.\n\nStories expire after 24 hours. Friends-only Stories require a confirmed friendship. Only owners and confirmed friends may capture Stories where supported. iPhone screenshots and external cameras cannot be prevented.\n\nBlock someone to end access immediately. Delete your account from Settings to queue removal of your personal media and account data.'
            : 'Respect boundaries. Chat starts only after a request is accepted. Friendship is a separate choice.\n\nNo harassment, threats, impersonation, spam or sharing another person’s private information. Report unsafe content using its menu, and block people you don’t want to interact with.\n\nThis is an invited adult pilot. A staffed safety contact and published operating policies must be assigned before opening to real participants.',
      ),
    ],
  );
}
