import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/location.dart';
import '../core/design.dart';
import '../core/appearance.dart';
import '../features/account/account_view.dart';
import '../features/safety/safety_view.dart';
import 'controller.dart';
import 'shell.dart';

class NearbyApp extends StatefulWidget {
  const NearbyApp(this.controller, {super.key, this.appearance});
  final AppController controller;
  final Appearance? appearance;
  @override
  State<NearbyApp> createState() => _NearbyAppState();
}

class _NearbyAppState extends State<NearbyApp> with WidgetsBindingObserver {
  final navigator = GlobalKey<NavigatorState>();
  late final appearance = widget.appearance ?? Appearance();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(gateRoutes);
    unawaited(appearance.load().catchError((_) {}));
    unawaited(widget.controller.start());
  }

  void gateRoutes() {
    if (widget.controller.stage != AppStage.ready &&
        !widget.controller.retainPresentation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.controller.stage != AppStage.ready &&
            !widget.controller.retainPresentation) {
          navigator.currentState?.popUntil((r) => r.isFirst);
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(gateRoutes);
    widget.controller.dispose();
    if (widget.appearance == null) appearance.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(
      widget.controller.setForeground(
        state == AppLifecycleState.resumed,
        transient: state == AppLifecycleState.inactive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appearance,
    builder: (context, _) => MaterialApp(
      navigatorKey: navigator,
      title: 'Nearby Connect',
      debugShowCheckedModeBanner: false,
      theme: NearbyDesign.theme(Brightness.light),
      darkTheme: NearbyDesign.theme(Brightness.dark),
      themeMode: appearance.mode,
      home: GateView(widget.controller, appearance),
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => GateView(widget.controller, appearance),
      ),
      builder: (context, child) => AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final c = widget.controller;
          final cover =
              !c.foreground ||
              (c.retainPresentation && c.stage == AppStage.checking) ||
              (c.stage != AppStage.ready &&
                  (navigator.currentState?.canPop() ?? false));
          return Stack(
            children: [
              ExcludeSemantics(
                excluding: cover,
                child: IgnorePointer(
                  ignoring: cover,
                  child: TickerMode(enabled: !cover, child: child!),
                ),
              ),
              if (cover)
                Positioned.fill(
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: const Center(
                      child: Icon(Icons.lock_outline_rounded, size: 38),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class GateView extends StatefulWidget {
  const GateView(this.c, this.appearance, {super.key});
  final AppController c;
  final Appearance appearance;
  @override
  State<GateView> createState() => _GateViewState();
}

class _GateViewState extends State<GateView> {
  bool help = false;
  Widget? retainedView;
  String? retainedUser, retainedSession;
  bool retainedRecovery = false;
  Widget remember(Widget view) {
    retainedView = view;
    retainedUser = widget.c.backend.userId;
    retainedSession = widget.c.backend.sessionIdentity;
    retainedRecovery = widget.c.backend.recovering;
    return view;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.c,
    builder: (context, _) {
      final c = widget.c;
      if (c.retainPresentation &&
          (c.stage == AppStage.background || c.stage == AppStage.checking) &&
          retainedUser == c.backend.userId &&
          retainedSession == c.backend.sessionIdentity &&
          retainedRecovery == c.backend.recovering &&
          retainedView != null) {
        // The app-level opaque curtain hides this mounted view and excludes its
        // semantics/input. Retaining the element avoids disposing its editable
        // text connection during a transient focus change. Hidden/paused,
        // account changes and failed entry checks discard it normally.
        return retainedView!;
      }
      retainedView = null;
      if (c.stage == AppStage.ready && !help && !c.backend.recovering) {
        return remember(
          HomeShell(
            c,
            appearance: widget.appearance,
            key: ValueKey('home:${c.backend.userId}:${c.presentationEpoch}'),
          ),
        );
      }
      final view = Scaffold(
        key: ValueKey('entry:${c.presentationEpoch}'),
        appBar: AppBar(
          title: const Brand(),
          actions: [
            IconButton(
              tooltip: 'Privacy and help',
              onPressed: () => setState(() => help = !help),
              icon: const Icon(Icons.help_outline_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Notice(c),
              if (c.busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: c.stage == AppStage.background
                    ? const Center(child: Icon(Icons.lock_outline_rounded))
                    : SingleChildScrollView(
                        key: const PageStorageKey('entry'),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 36),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: help
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Your safety, first.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                      ),
                                      const SizedBox(height: 16),
                                      const Text(
                                        'Choose when you’re visible. Your exact position stays private. Be kind, respect boundaries and report harassment, impersonation or threats. Stories expire after 24 hours. Only confirmed friends may capture someone else’s Story where supported. iPhone screenshots and external cameras cannot be prevented.',
                                      ),
                                      SafetyAccountPanel(
                                        c,
                                        key: ValueKey(
                                          'help-account:${c.backend.userId}',
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            setState(() => help = false),
                                        child: const Text('Close help'),
                                      ),
                                    ],
                                  )
                                : c.backend.recovering
                                ? AccountView(
                                    c,
                                    key: const ValueKey('recovery-entry'),
                                  )
                                : switch (c.stage) {
                                    AppStage.checking => const Padding(
                                      padding: EdgeInsets.all(70),
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          semanticsLabel: 'Checking access',
                                        ),
                                      ),
                                    ),
                                    AppStage.location => Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        const SizedBox(height: 36),
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: Container(
                                            padding: const EdgeInsets.all(20),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                            ),
                                            child: Icon(
                                              Icons.near_me_outlined,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              size: 46,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 28),
                                        Text(
                                          'Good connections.\nCloser to you.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineLarge,
                                        ),
                                        const SizedBox(height: 14),
                                        Text(
                                          'Meet people within about 500 metres. You choose when to be seen; your exact location stays private.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyLarge,
                                        ),
                                        const SizedBox(height: 32),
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
                                            c.locationState.access ==
                                                    LocationAccess.granted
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
                                        const SizedBox(height: 12),
                                        Text(
                                          'Foreground location is required for this private pilot. Permission never makes you visible.',
                                          textAlign: TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                    AppStage.signedOut => AccountView(
                                      c,
                                      key: const ValueKey('account-entry'),
                                    ),
                                    AppStage.onboarding => ProfileForm(
                                      c,
                                      key: ValueKey(
                                        'onboarding:${c.backend.userId}',
                                      ),
                                    ),
                                    AppStage.unavailable => EmptyState(
                                      Icons.cloud_off_outlined,
                                      'Let’s reconnect',
                                      'Your account or connection is unavailable.',
                                      action: 'Retry',
                                      onAction: c.recheck,
                                    ),
                                    _ => const SizedBox.shrink(),
                                  },
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
      return c.stage == AppStage.signedOut ||
              c.stage == AppStage.onboarding ||
              c.stage == AppStage.ready
          ? remember(view)
          : view;
    },
  );
}
