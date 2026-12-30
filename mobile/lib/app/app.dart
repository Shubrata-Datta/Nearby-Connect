import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/location.dart';
import '../features/account/account_view.dart';
import '../features/safety/safety_view.dart';
import 'controller.dart';
import 'shell.dart';

class NearbyApp extends StatefulWidget {
  const NearbyApp(this.controller, {super.key});
  final AppController controller;
  @override
  State<NearbyApp> createState() => _NearbyAppState();
}

class _NearbyAppState extends State<NearbyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(widget.controller.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(
      widget.controller.setForeground(state == AppLifecycleState.resumed),
    );
  }

  Route<void> route([RouteSettings? settings]) => MaterialPageRoute<void>(
    settings: settings,
    builder: (_) => _GateView(widget.controller),
  );
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Nearby',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
    onGenerateInitialRoutes: (_) => [route()],
    onGenerateRoute: route,
  );
}

class _GateView extends StatefulWidget {
  const _GateView(this.controller);
  final AppController controller;
  @override
  State<_GateView> createState() => _GateViewState();
}

class _GateViewState extends State<_GateView> {
  bool help = false;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final c = widget.controller, stage = c.stage;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Nearby'),
          actions: [
            IconButton(
              tooltip: 'Privacy and help',
              onPressed: () => setState(() => help = !help),
              icon: const Icon(Icons.help_outline),
            ),
            if (c.backend.userId != null)
              IconButton(
                tooltip: 'Sign out',
                onPressed: c.busy ? null : c.signOut,
                icon: const Icon(Icons.logout),
              ),
          ],
        ),
        body: SafeArea(
          child: stage == AppStage.background
              ? const Center(child: Text('Nearby is paused'))
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (c.busy)
                      const LinearProgressIndicator(semanticsLabel: 'Working'),
                    if (c.notice != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(c.notice!, semanticsLabel: c.notice),
                      ),
                    if (help) ...[
                      const Text(
                        'Privacy and community guidelines',
                        style: TextStyle(fontSize: 22),
                      ),
                      const Text(
                        'Nearby uses foreground location for a private adult pilot. Permission never makes you visible. '
                        'Do not harass, threaten, impersonate or share private information. Block and report unsafe behavior. '
                        'Only confirmed friends may capture Stories where supported. iPhone screenshots and external cameras cannot be prevented. '
                        'Current location is replaced, never kept as a movement trail. Stories expire after 24 hours. '
                        'No real participants until the pilot operator has provided a working safety contact.',
                      ),
                      SafetyAccountPanel(
                        c,
                        key: ValueKey('help-account:${c.backend.userId}'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => help = false),
                        child: const Text('Close help'),
                      ),
                    ] else if (c.backend.recovering)
                      AccountView(c, key: const ValueKey('recovery-entry'))
                    else
                      switch (stage) {
                        AppStage.checking => const Center(
                          child: CircularProgressIndicator(
                            semanticsLabel: 'Checking access',
                          ),
                        ),
                        AppStage.location => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Icon(Icons.location_on_outlined, size: 64),
                            const Text(
                              'Meet nearby. Stay in control.',
                              style: TextStyle(fontSize: 28),
                            ),
                            const Text(
                              'Nearby uses your location while the app is open to find people within about 500 metres. '
                              'You choose when others can see your profile. We never show them your exact position.',
                            ),
                            const SizedBox(height: 16),
                            Text(
                              c.locationState.access != LocationAccess.granted
                                  ? 'Foreground location permission is required for this private pilot.'
                                  : 'Turn on phone location to continue.',
                            ),
                            FilledButton(
                              onPressed: c.busy
                                  ? null
                                  : c.locationState.access ==
                                        LocationAccess.granted
                                  ? c.location.locationSettings
                                  : c.locationState.access ==
                                        LocationAccess.restricted
                                  ? c.location.appSettings
                                  : c.requestLocation,
                              child: Text(
                                c.locationState.access == LocationAccess.granted
                                    ? 'Open location settings'
                                    : c.locationState.access ==
                                          LocationAccess.restricted
                                    ? 'Open app settings'
                                    : 'Allow location',
                              ),
                            ),
                            TextButton(
                              onPressed: c.recheck,
                              child: const Text('Check again'),
                            ),
                          ],
                        ),
                        AppStage.signedOut => AccountView(
                          c,
                          key: const ValueKey('account-entry'),
                        ),
                        AppStage.onboarding => ProfileForm(
                          c,
                          key: ValueKey('onboarding:${c.backend.userId}'),
                        ),
                        AppStage.unavailable => Column(
                          children: [
                            const Text('Account or service unavailable'),
                            FilledButton(
                              onPressed: c.recheck,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                        AppStage.ready => HomeShell(
                          c,
                          key: ValueKey('home:${c.backend.userId}'),
                        ),
                        AppStage.background => const SizedBox.shrink(),
                      },
                  ],
                ),
        ),
      );
    },
  );
}
