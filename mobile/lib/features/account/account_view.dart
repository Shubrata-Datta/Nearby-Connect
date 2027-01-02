import 'package:material_ui/material_ui.dart';

import '../../app/controller.dart';
import '../../core/design.dart';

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
  final emailFocus = FocusNode(),
      passwordFocus = FocusNode(),
      codeFocus = FocusNode();
  String mode = 'login';
  bool show = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    emailFocus.dispose();
    passwordFocus.dispose();
    codeFocus.dispose();
    super.dispose();
  }

  Future<void> submit() => widget.controller.run(() async {
    final c = widget.controller;
    if (c.backend.recovering) {
      if (password.text.length < 12) {
        c.notice = 'Choose a password with at least 12 characters.';
        return;
      }
      await c.backend.password(password.text);
      await c.recheck();
      return;
    }
    if (!email.text.trim().contains('@')) {
      c.notice = 'Enter a valid email address.';
      return;
    }
    if (mode == 'login') {
      await c.signIn(email.text, password.text);
    } else if (mode == 'register') {
      if (password.text.length < 12) {
        c.notice = 'Choose a password with at least 12 characters.';
        return;
      }
      await c.backend.register(email.text, password.text);
      if (mounted) setState(() => mode = 'verify');
      c.notice = 'Check your inbox for a verification link or code.';
    } else if (mode == 'recover') {
      await c.backend.recover(email.text);
      if (mounted) setState(() => mode = 'verifyRecovery');
      c.notice = 'If this account is eligible, recovery instructions will arrive by email.';
    } else {
      await c.backend.verify(
        email.text,
        code.text,
        recovery: mode == 'verifyRecovery',
      );
      await c.recheck();
    }
  });
  @override
  Widget build(BuildContext context) {
    final c = widget.controller, reset = c.backend.recovering;
    final verify = mode == 'verify' || mode == 'verifyRecovery';
    final title = reset
        ? 'A fresh start.'
        : switch (mode) {
            'register' => 'Find your people.',
            'recover' => 'Let’s get you back.',
            'verify' || 'verifyRecovery' => 'Check your inbox.',
            _ => 'Welcome back.',
          };
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 26),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: NearbyDesign.story,
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.waving_hand_outlined,
                color: Colors.white,
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 9),
          Text(
            reset
                ? 'Choose a new password to secure your account.'
                : verify
                ? 'Open the link in your email, or enter the code below.'
                : mode == 'register'
                ? 'Real connections start nearby. You’re always in control.'
                : mode == 'recover'
                ? 'We’ll send recovery instructions to your email.'
                : 'A familiar face. A new conversation. Your nearby community.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 30),
          if (!reset)
            TextField(
              controller: email,
              focusNode: emailFocus,
              autofillHints: const [AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              textInputAction: mode == 'recover'
                  ? TextInputAction.done
                  : TextInputAction.next,
              onSubmitted: (_) {
                if (mode == 'recover') {
                  if (!c.busy) submit();
                } else {
                  (verify ? codeFocus : passwordFocus).requestFocus();
                }
              },
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
            ),
          if (reset || mode == 'login' || mode == 'register') ...[
            const SizedBox(height: 14),
            TextField(
              controller: password,
              focusNode: passwordFocus,
              obscureText: !show,
              autofillHints: [
                mode == 'register' || reset
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
              ],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => c.busy ? null : submit(),
              decoration: InputDecoration(
                labelText: reset ? 'New password' : 'Password',
                helperText: mode == 'register' || reset
                    ? 'At least 12 characters'
                    : null,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: show ? 'Hide password' : 'Show password',
                  onPressed: () {
                    setState(() => show = !show);
                    passwordFocus.requestFocus();
                  },
                  icon: Icon(
                    show
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
            ),
          ],
          if (verify) ...[
            const SizedBox(height: 14),
            TextField(
              controller: code,
              focusNode: codeFocus,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 8,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => c.busy ? null : submit(),
              decoration: InputDecoration(
                labelText: mode == 'verifyRecovery'
                    ? 'Recovery email code'
                    : 'Verification email code',
              ),
            ),
          ],
          if (mode == 'login' && !reset)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => mode = 'recover'),
                child: const Text('Forgot password?'),
              ),
            ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: c.busy ? null : submit,
            child: Text(
              reset
                  ? 'Save new password'
                  : switch (mode) {
                      'register' => 'Create account',
                      'recover' => 'Recover account',
                      'verify' || 'verifyRecovery' => 'Verify email code',
                      _ => 'Sign in',
                    },
            ),
          ),
          const SizedBox(height: 18),
          if (!reset)
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  mode == 'login'
                      ? 'New around here?'
                      : 'Already have an account?',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextButton(
                  onPressed: () => setState(
                    () => mode = mode == 'login' ? 'register' : 'login',
                  ),
                  child: Text(
                    mode == 'login' ? 'Create account' : 'Sign in instead',
                  ),
                ),
              ],
            ),
          const SizedBox(height: 22),
          Text(
            'PRIVATE ADULT PILOT · INVITATION ONLY',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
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
