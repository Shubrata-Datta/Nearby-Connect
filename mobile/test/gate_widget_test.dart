import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/location.dart';

import 'support/fakes.dart';

void main() {
  testWidgets(
    'T03 denied deep route never draws private content or prompts automatically',
    (tester) async {
      final backend = TestBackend();
      final location = TestLocation()
        ..state = const LocationState(LocationAccess.denied, true);
      await tester.pumpWidget(NearbyApp(AppController(backend, location)));
      await tester.pumpAndSettle();
      expect(find.text('Good connections.\nCloser to you.'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(location.requests, 0);
      expect(backend.calls, isEmpty);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.pushNamed('/chat/unknown'));
      await tester.pumpAndSettle();
      expect(find.text('Allow location'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Allow location'), findsOneWidget);
    },
  );
  test('T04 T05 resume rechecks permission without a new prompt', () async {
    final b = TestBackend(), l = TestLocation();
    final c = AppController(b, l);
    await c.start();
    expect(c.stage, AppStage.ready);
    expect(l.requests, 0);
    await c.setForeground(false);
    expect(c.stage, AppStage.background);
    expect(c.me, isNull);
    l.state = const LocationState(LocationAccess.granted, false);
    await c.setForeground(true);
    expect(c.stage, AppStage.location);
    expect(l.requests, 0);
    c.dispose();
  });
  test('T07 response from previous account is discarded', () async {
    final b = TestBackend(), l = TestLocation();
    final slow = Completer<Map<String, dynamic>>();
    b.handler = (op, a) => slow.future;
    final c = AppController(b, l);
    final initial = c.start();
    await Future<void>.delayed(Duration.zero);
    await c.setForeground(false);
    slow.complete({'display_name': 'private-old-user', 'onboarded': true});
    await initial;
    expect(c.me, isNull);
    expect(c.stage, AppStage.background);
    c.dispose();
  });
}
