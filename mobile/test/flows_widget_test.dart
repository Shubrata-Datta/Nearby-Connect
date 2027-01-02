import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/app/shell.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/capture.dart';
import 'package:nearby/core/location.dart';
import 'package:nearby/features/chat/chat_view.dart';
import 'package:nearby/features/stories/story_view.dart';

import 'support/fakes.dart';

class SafeCapture implements CapturePort {
  @override
  Future<bool> enter() async => true;
  @override
  Future<void> protect(bool value) async {}
  @override
  Future<void> exit() async {}
}

Widget surface(Widget child) => MaterialApp(
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);
void main() {
  testWidgets('T07 T32 retry survives notices, blocking and account change', (
    tester,
  ) async {
    final b = TestBackend(), l = TestLocation();
    var blocked = false;
    b.handler = (op, args) async {
      if (op == 'bootstrap') return b.profile;
      if (op == 'list_inbox' && args['kind'] == 'chats') {
        return {
          'items': [
            {
              'id': 'chat',
              'profile': {'id': 'rafi', 'display_name': 'Rafi'},
            },
          ],
        };
      }
      if (op == 'list_messages') {
        if (blocked) throw const ApiFailure('UNAVAILABLE');
        return {
          'items': [],
          'profile': {'id': 'rafi', 'display_name': 'Rafi'},
        };
      }
      if (op == 'send_message') {
        throw const ApiFailure('RATE_LIMITED', retryAfter: 42);
      }
      if (op == 'block_user') blocked = true;
      return {'items': []};
    };
    final c = AppController(b, l);
    await tester.pumpWidget(NearbyApp(c));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NavigationDestination).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rafi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Synthetic limited send');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(find.text('Please wait 42 seconds and retry.'), findsOneWidget);
    expect(find.text('Retry same message'), findsOneWidget);
    await tester.tap(find.byTooltip('Conversation options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm block'));
    await tester.pumpAndSettle();
    expect(blocked, true);
    expect(b.calls, contains('block_user'));
    b.id = 'tuli';
    b.profile = {'id': 'tuli', 'display_name': 'Tuli', 'onboarded': true};
    await c.recheck();
    await tester.pumpAndSettle();
    expect(c.me?['display_name'], 'Tuli');
    expect(find.byType(ChatView), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'T21 duplicate taps and Unicode handle retry keep the same message ID',
    (tester) async {
      final b = TestBackend(), l = TestLocation();
      final c = AppController(b, l)
        ..stage = AppStage.ready
        ..me = b.profile;
      final delayed = Completer<Json>();
      final sent = <Json>[];
      b.handler = (op, a) async {
        if (op == 'send_message') {
          sent.add({...a});
          if (sent.length == 1) return delayed.future;
          return {'id': 'saved'};
        }
        return op == 'bootstrap' ? b.profile : {'items': []};
      };
      await tester.pumpWidget(
        AnimatedBuilder(
          animation: c,
          builder: (context, _) => surface(ChatView(c, 'chat')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'হ্যালো @fictional https://example.invalid',
      );
      await tester.tap(find.byTooltip('Send message'));
      await tester.tap(find.byTooltip('Send message'));
      await tester.pump();
      expect(sent.length, 1);
      delayed.completeError(const ApiFailure('NETWORK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry same message'));
      await tester.pumpAndSettle();
      expect(sent.length, 2);
      expect(sent[0]['client_id'], sent[1]['client_id']);
      expect(sent[1]['body'], 'হ্যালো @fictional https://example.invalid');
      expect(find.text('Instagram'), findsNothing);
      expect(find.text('Facebook'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
  testWidgets(
    'T24 stranger Story action makes request without a composer or message body',
    (tester) async {
      final b = TestBackend(), l = TestLocation();
      final c = AppController(b, l)
        ..stage = AppStage.ready
        ..me = b.profile;
      Json? requested;
      b.handler = (op, a) async {
        if (op == 'open_story') {
          final now = DateTime.now().toUtc();
          return {
            'id': 'story',
            'body': 'A synthetic Story',
            'author': {'id': 'rafi', 'display_name': 'Rafi'},
            'may_capture': false,
            'server_now': now.toIso8601String(),
            'authorization_until': now
                .add(const Duration(seconds: 3))
                .toIso8601String(),
          };
        }
        if (op == 'reply_story') {
          requested = {...a};
          return {'sent': false, 'request_id': 'request'};
        }
        return op == 'bootstrap' ? b.profile : {};
      };
      await tester.pumpWidget(
        surface(StoryViewer(c, 'story', capture: SafeCapture())),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Request chat'));
      await tester.pumpAndSettle();
      expect(requested, {'story_id': 'story'});
      expect(b.calls, isNot(contains('send_message')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      c.dispose();
    },
  );
  testWidgets(
    'T33 help and secure account deletion remain reachable with denied location',
    (tester) async {
      final b = TestBackend(),
          l = TestLocation()
            ..state = const LocationState(LocationAccess.denied, true);
      await tester.pumpWidget(NearbyApp(AppController(b, l)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Privacy and help'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Account access and deletion'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Account access and deletion'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'T35 narrow phone, large text and all five tabs have no layout exceptions',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final b = TestBackend(), l = TestLocation();
      final c = AppController(b, l)
        ..stage = AppStage.ready
        ..me = b.profile;
      b.handler = (op, a) async =>
          op == 'moderator_status' ? {'moderator': false} : {'items': []};
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: HomeShell(c),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byType(NavigationDestination).at(i));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'tab $i');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
    },
  );
}
