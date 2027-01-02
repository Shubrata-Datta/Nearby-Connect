import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/location.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

class RecheckingLocation extends TestLocation {
  Completer<LocationState>? next;
  @override
  Future<LocationState> inspect() => next?.future ?? super.inspect();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('P9 denied refresh removes the retained private composer', (
    t,
  ) async {
    final backend = TestBackend(), pending = Completer<Json>();
    var loading = false;
    backend.handler = (op, args) async {
      if (op == 'bootstrap') return backend.profile;
      if (op == 'list_messages' && loading) return pending.future;
      return {'items': []};
    };
    final c = AppController(backend, TestLocation());
    await t.pumpWidget(NearbyApp(c));
    await t.pumpAndSettle();
    c.openPage('chat', 'chat');
    await t.pumpAndSettle();
    t
            .widget<TextField>(find.widgetWithText(TextField, 'Message'))
            .controller!
            .text =
        'Private unsent draft';
    loading = true;
    c.revision++;
    c.changed();
    await t.pump();
    pending.completeError(const ApiFailure('UNAVAILABLE'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Message'), findsNothing);
    expect(find.text('Private unsent draft'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'P9 message refresh retains the focused composer while private data is covered',
    (t) async {
      final backend = TestBackend(), pending = Completer<Json>();
      var loading = false;
      backend.handler = (op, args) async {
        if (op == 'bootstrap') return backend.profile;
        if (op == 'list_messages' && loading) return pending.future;
        return {'items': []};
      };
      final c = AppController(backend, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      c.openPage('chat', 'chat');
      await t.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'Message');
      await t.tap(field);
      await t.pump();
      final editable = t.state<EditableTextState>(find.byType(EditableText));
      t.widget<TextField>(field).controller!.text =
          'Unsent native keyboard draft';
      loading = true;
      c.revision++;
      c.changed();
      await t.pump();
      await t.pump(const Duration(milliseconds: 10));
      final retained = editable.mounted;
      pending.complete({'items': []});
      await t.pumpAndSettle();
      expect(
        retained,
        true,
        reason: 'A Realtime refresh must not dispose the text input connection',
      );
      expect(
        t.widget<TextField>(field).controller!.text,
        'Unsent native keyboard draft',
      );
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('P9 keyboard insets retain the login field, focus and text', (
    t,
  ) async {
    t.view.physicalSize = const Size(480, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    final c = AppController(TestBackend()..id = null, TestLocation());
    await t.pumpWidget(NearbyApp(c));
    await t.pumpAndSettle();
    final email = find.widgetWithText(TextField, 'Email');
    await t.tap(email);
    await t.pump();
    final field = t.widget<TextField>(email);
    field.controller!.text = 'keyboard@example.invalid';
    final editable = t.state<EditableTextState>(
      find.byType(EditableText).first,
    );
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(
      t.state<EditableTextState>(find.byType(EditableText).first),
      same(editable),
    );
    expect(editable.widget.focusNode.hasFocus, true);
    expect(field.controller!.text, 'keyboard@example.invalid');
    t.view.viewInsets = FakeViewPadding.zero;
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(email).controller!.text,
      'keyboard@example.invalid',
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'P9 transient inactive/resume retains the entry form and typed text',
    (t) async {
      final c = AppController(TestBackend()..id = null, TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      final email = find.widgetWithText(TextField, 'Email');
      t.widget<TextField>(email).controller!.text = 'keyboard@example.invalid';
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pumpAndSettle();
      expect(c.foreground, false);
      expect(c.me, isNull);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(email).controller!.text,
        'keyboard@example.invalid',
      );
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('P9 Next and password visibility preserve input and focus', (
    t,
  ) async {
    final c = AppController(TestBackend()..id = null, TestLocation());
    await t.pumpWidget(NearbyApp(c));
    await t.pumpAndSettle();
    final email = find.widgetWithText(TextField, 'Email');
    final password = find.widgetWithText(TextField, 'Password');
    await t.tap(email);
    await t.pump();
    t.widget<TextField>(email).controller!.text = 'keyboard@example.invalid';
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pump();
    expect(t.widget<TextField>(password).focusNode!.hasFocus, true);
    t.widget<TextField>(password).controller!.text = 'Synthetic-password-123';
    await t.ensureVisible(find.byTooltip('Show password'));
    await t.tap(find.byTooltip('Show password'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(password).obscureText, false);
    expect(t.widget<TextField>(password).focusNode!.hasFocus, true);
    expect(
      t.widget<TextField>(password).controller!.text,
      'Synthetic-password-123',
    );
    await t.tap(find.byTooltip('Hide password'));
    await t.pumpAndSettle();
    expect(
      t.widget<TextField>(password).controller!.text,
      'Synthetic-password-123',
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  for (final mode in ['register', 'recover']) {
    testWidgets('P9 $mode survives an unchanged permission/account recheck', (
      t,
    ) async {
      final location = RecheckingLocation();
      final c = AppController(TestBackend()..id = null, location);
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      await t.ensureVisible(
        find.text(mode == 'register' ? 'Create account' : 'Forgot password?'),
      );
      await t.tap(
        find.text(mode == 'register' ? 'Create account' : 'Forgot password?'),
      );
      await t.pumpAndSettle();
      final email = find.widgetWithText(TextField, 'Email');
      t.widget<TextField>(email).controller!.text = 'keyboard@example.invalid';
      location.next = Completer<LocationState>();
      final recheck = c.recheck();
      await t.pump();
      expect(c.stage, AppStage.checking);
      location.next!.complete(location.state);
      await recheck;
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(email).controller!.text,
        'keyboard@example.invalid',
      );
      expect(
        find.text(
          mode == 'register' ? 'Find your people.' : 'Let’s get you back.',
        ),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final target in [
    (page: 'chat', label: 'Message'),
    (page: 'edit', label: 'Display name'),
    (page: 'create', label: 'Your Story'),
    (page: 'password', label: 'Current password'),
    (page: 'problem', label: 'What went wrong?'),
    (page: 'accountAccess', label: 'Your email for secure sign-in'),
  ]) {
    testWidgets(
      'P9 ${target.page} preserves its editable element through insets and transient revalidation',
      (t) async {
        addTearDown(t.view.resetViewInsets);
        final c = AppController(TestBackend(), TestLocation());
        await t.pumpWidget(NearbyApp(c));
        await t.pumpAndSettle();
        if (target.page == 'create') {
          c.selectTab(2);
        } else {
          c.openPage(target.page, target.page == 'chat' ? 'test-chat' : null);
        }
        await t.pumpAndSettle();
        final finder = find.widgetWithText(TextField, target.label);
        await t.ensureVisible(finder);
        await t.tap(finder);
        await t.pump();
        final controller = t.widget<TextField>(finder).controller!;
        controller.text = 'Synthetic keyboard draft';
        final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
        final controllers = fields.map((f) => f.controller!).toList();
        final texts = controllers.map((f) => f.text).toList();
        t.view.viewInsets = const FakeViewPadding(bottom: 220);
        await t.pumpAndSettle();
        expect(t.widget<TextField>(finder).controller, same(controller));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await t.pumpAndSettle();
        expect(c.foreground, false);
        expect(c.me, isNull);
        var ran = false;
        await c.run(() async {
          ran = true;
        });
        expect(
          ran,
          false,
          reason: 'Hidden keyboard actions must not submit private work',
        );
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(t.widget<TextField>(finder).controller, same(controller));
        expect(controller.text, 'Synthetic keyboard draft');
        expect(
          t
              .widgetList<TextField>(find.byType(TextField))
              .map((f) => f.controller),
          orderedEquals(controllers),
        );
        expect(controllers.map((f) => f.text), orderedEquals(texts));
        expect(
          c.routes.lastOrNull?.page,
          target.page == 'create' ? null : target.page,
        );
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'P9 hidden state and revoked permission still discard retained private views',
    (t) async {
      final c = AppController(TestBackend(), TestLocation());
      await t.pumpWidget(NearbyApp(c));
      await t.pumpAndSettle();
      c.openPage('edit');
      await t.pumpAndSettle();
      final old = t
          .widget<TextField>(find.widgetWithText(TextField, 'Display name'))
          .controller!;
      old.text = 'Private unsaved draft';
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await t.pumpAndSettle();
      expect(c.retainPresentation, false);
      expect(c.presentationEpoch, 1);
      (c.location as TestLocation).state = const LocationState(
        LocationAccess.denied,
        true,
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(c.stage, AppStage.location);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
