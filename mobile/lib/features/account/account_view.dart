import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';

class AccountView extends StatefulWidget {
  const AccountView(this.controller, {super.key});
  final AppController controller;
  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  final email = TextEditingController(),
      password = TextEditingController(),
      code = TextEditingController();
  bool recovery = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          c.backend.recovering
              ? 'Choose a new password'
              : 'Your nearby community',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const Text(
          'An invited adult pilot. You start invisible. Verify your email before joining.',
        ),
        TextField(
          controller: email,
          decoration: const InputDecoration(labelText: 'Email'),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
        ),
        TextField(
          controller: password,
          decoration: const InputDecoration(
            labelText: 'Password (at least 12 characters)',
          ),
          obscureText: true,
        ),
        const SizedBox(height: 16),
        if (c.backend.recovering)
          FilledButton(
            onPressed: c.busy
                ? null
                : () => c.run(() async {
                    await c.backend.password(password.text);
                    await c.recheck();
                  }),
            child: const Text('Save new password'),
          )
        else ...[
          FilledButton(
            onPressed: c.busy
                ? null
                : () => c.run(() async {
                    await c.backend.signIn(email.text, password.text);
                    await c.recheck();
                  }),
            child: const Text('Sign in'),
          ),
          OutlinedButton(
            onPressed: c.busy
                ? null
                : () => c.run(() async {
                    await c.backend.register(email.text, password.text);
                    c.notice = 'Check your email inbox. Open the verification link, or enter the supplied code below.';
                  }),
            child: const Text('Create account'),
          ),
          TextButton(
            onPressed: c.busy
                ? null
                : () => c.run(() async {
                    await c.backend.recover(email.text);
                    setState(() => recovery = true);
                    c.notice = 'If an account is eligible, recovery instructions will arrive in its email inbox.';
                  }),
            child: const Text('Recover account'),
          ),
          TextField(
            controller: code,
            decoration: InputDecoration(
              labelText: recovery
                  ? 'Recovery email code'
                  : 'Verification email code',
            ),
            keyboardType: TextInputType.number,
          ),
          TextButton(
            onPressed: c.busy
                ? null
                : () => c.run(() async {
                    await c.backend.verify(
                      email.text,
                      code.text,
                      recovery: recovery,
                    );
                    await c.recheck();
                  }),
            child: const Text('Verify email code'),
          ),
        ],
      ],
    );
  }
}

class ProfileForm extends StatefulWidget {
  const ProfileForm(this.controller, {super.key});
  final AppController controller;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  late final name = TextEditingController(
    text: widget.controller.me?['display_name'] as String? ?? '',
  );
  late final bio = TextEditingController(
    text: widget.controller.me?['bio'] as String? ?? '',
  );
  late final interests = TextEditingController(
    text: (widget.controller.me?['interests'] as List? ?? []).join(', '),
  );
  bool adult = false, terms = false;
  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    interests.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final onboarded = c.me?['onboarded'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your profile', style: Theme.of(context).textTheme.headlineSmall),
        TextField(
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Display name'),
        ),
        TextField(
          controller: bio,
          maxLength: 240,
          decoration: const InputDecoration(labelText: 'Short bio (optional)'),
        ),
        TextField(
          controller: interests,
          decoration: const InputDecoration(
            labelText: 'Interests, separated by commas (optional)',
          ),
        ),
        if (!onboarded) ...[
          CheckboxListTile(
            value: adult,
            onChanged: (v) => setState(() => adult = v ?? false),
            title: const Text(
              'I am at least 18 and invited to this private pilot',
            ),
          ),
          CheckboxListTile(
            value: terms,
            onChanged: (v) => setState(() => terms = v ?? false),
            title: const Text(
              'I agree to the community guidelines and location privacy notice',
            ),
          ),
        ],
        FilledButton(
          onPressed: c.busy || (!onboarded && (!adult || !terms))
              ? null
              : () => c.saveProfile({
                  'display_name': name.text,
                  'bio': bio.text,
                  'interests': interests.text
                      .split(',')
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)
                      .toList(),
                  if (!onboarded) 'adult': adult,
                  if (!onboarded) 'terms': 'pilot-1',
                }),
          child: const Text('Save profile'),
        ),
      ],
    );
  }
}
