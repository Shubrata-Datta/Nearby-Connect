import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/app/shell.dart';
import 'package:nearby/core/design.dart';
import 'package:nearby/core/appearance.dart';
import 'package:nearby/features/profile/profile_view.dart';

import 'support/fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('P9 Share and Profile logout stay visible at 480 x 800', (
    t,
  ) async {
    t.view.physicalSize = const Size(480, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final b = TestBackend()
      ..profile = {
        'id': 'mina',
        'display_name': 'Mina Rahman',
        'bio': 'Little moments, meaningful connections.',
        'interests': ['Photography', 'Coffee', 'Books'],
        'onboarded': true,
      };
    final c = AppController(b, TestLocation());
    await t.pumpWidget(NearbyApp(c));
    await t.pumpAndSettle();
    c.selectTab(2);
    await t.pumpAndSettle();
    expect(
      t.getRect(find.widgetWithText(FilledButton, 'Share Story')).bottom,
      lessThanOrEqualTo(t.getRect(find.byType(NavigationBar)).top),
    );
    c.selectTab(4);
    await t.pumpAndSettle();
    expect(
      t.getRect(find.widgetWithText(OutlinedButton, 'Log out')).bottom,
      lessThanOrEqualTo(t.getRect(find.byType(NavigationBar)).top),
    );
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
  test(
    'P9 appearance defaults light and persists dark/system preferences',
    () async {
      final a = Appearance();
      addTearDown(a.dispose);
      await a.load();
      expect(a.mode, ThemeMode.light);
      await a.set(ThemeMode.dark);
      final next = Appearance();
      addTearDown(next.dispose);
      await next.load();
      expect(next.mode, ThemeMode.dark);
      await next.set(ThemeMode.system);
      final last = Appearance();
      addTearDown(last.dispose);
      await last.load();
      expect(last.mode, ThemeMode.system);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'P9 all five tabs and settings fit 320px / 2x text in ${brightness.name}',
      (t) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final b = TestBackend(), c = AppController(b, TestLocation());
        await c.start();
        b.handler = (op, a) async =>
            op == 'bootstrap' ? b.profile : {'items': []};
        await t.pumpWidget(
          MaterialApp(
            theme: NearbyDesign.theme(brightness),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(2),
              ),
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) => HomeShell(c),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          await t.tap(find.byType(NavigationDestination).at(i));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: 'tab $i / $brightness');
          final bar = t.getRect(find.byType(NavigationBar));
          expect(bar.bottom, 640);
          expect(bar.top, greaterThan(480));
        }
        await t.tap(find.byTooltip('Settings'));
        await t.pumpAndSettle();
        expect(find.byType(SettingsView), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        c.dispose();
      },
    );
  }
  testWidgets(
    'P9 Create text/audience survive tab changes, background and foreground',
    (t) async {
      final b = TestBackend(), c = AppController(b, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      await t.tap(find.byType(NavigationDestination).at(2));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextField, 'Your Story'),
        'একটি ব্যক্তিগত খসড়া',
      );
      c.drafts.story.audience = 'nearby';
      c.drafts.changed();
      await t.tap(find.byType(NavigationDestination).at(0));
      await t.pumpAndSettle();
      await t.tap(find.byType(NavigationDestination).at(2));
      await t.pumpAndSettle();
      expect(find.text('একটি ব্যক্তিগত খসড়া'), findsOneWidget);
      expect(c.drafts.story.audience, 'nearby');
      await c.setForeground(false);
      await t.pumpAndSettle();
      expect(find.text('একটি ব্যক্তিগত খসড়া'), findsNothing);
      await c.setForeground(true);
      await t.pumpAndSettle();
      expect(c.tab, 2);
      expect(find.text('একটি ব্যক্তিগত খসড়া'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'P9 Profile logout confirms, cancels safely and prevents Back returning to app',
    (t) async {
      final b = TestBackend(), c = AppController(b, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      await t.tap(find.byType(NavigationDestination).at(4));
      await t.pumpAndSettle();
      await t.ensureVisible(find.widgetWithText(OutlinedButton, 'Log out'));
      await t.tap(find.widgetWithText(OutlinedButton, 'Log out'));
      await t.pumpAndSettle();
      expect(find.text('Log out of Nearby?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(c.stage, AppStage.ready);
      await t.tap(find.widgetWithText(OutlinedButton, 'Log out'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Log out'));
      await t.pumpAndSettle();
      expect(c.stage, AppStage.signedOut);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Welcome back.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'P9 login and registration are separate and password toggle works',
    (t) async {
      final b = TestBackend()..id = null, c = AppController(b, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      expect(find.text('Welcome back.'), findsOneWidget);
      await t.ensureVisible(find.text('Create account'));
      await t.tap(find.text('Create account'));
      await t.pumpAndSettle();
      expect(find.text('Find your people.'), findsOneWidget);
      final password = find.widgetWithText(TextField, 'Password');
      expect(t.widget<TextField>(password).obscureText, true);
      await t.ensureVisible(find.byTooltip('Show password'));
      await t.tap(find.byTooltip('Show password'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(password).obscureText, false);
      await t.ensureVisible(find.text('Sign in instead'));
      await t.tap(find.text('Sign in instead'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Forgot password?'));
      await t.tap(find.text('Forgot password?'));
      await t.pumpAndSettle();
      expect(find.text('Let’s get you back.'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'P9 Android Back closes detail, then returns a selected tab to Home',
    (t) async {
      final b = TestBackend(), c = AppController(b, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      c.selectTab(4);
      c.openPage('settings');
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(c.routes, isEmpty);
      expect(c.tab, 4);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(c.tab, 0);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
