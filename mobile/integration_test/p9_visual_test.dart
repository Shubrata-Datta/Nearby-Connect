// Synthetic, test-only UI fixtures. Never used by lib/main.dart or a release APK.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';

import '../test/support/fakes.dart';

class VisualBackend extends TestBackend {
  VisualBackend() {
    id = null;
    profile = mina;
    handler = respond;
  }
  static final mina = <String, dynamic>{
    'id': 'mina',
    'display_name': 'Mina Rahman',
    'bio': 'Little moments, meaningful connections.',
    'interests': ['Photography', 'Coffee', 'Books'],
    'onboarded': true,
  };
  static final rafi = <String, dynamic>{
    'id': 'rafi',
    'display_name': 'Rafi Ahmed',
    'bio': 'Here for good coffee and better conversations.',
    'interests': ['Coffee', 'Design'],
  };
  static final tuli = <String, dynamic>{
    'id': 'tuli',
    'display_name': 'তুলি',
    'bio': 'বই, গান আর ছোট ছোট গল্প।',
    'interests': ['Books', 'Art'],
  };
  bool visible = false;
  Future<Json> respond(String op, Json a) async {
    final now = DateTime.now().toUtc();
    return switch (op) {
      'bootstrap' => profile,
      'visibility_state' => {'server_now': now.toIso8601String()},
      'start_visibility' => {
        'session_id': 'visual-session',
        'until_at': now.add(const Duration(minutes: 30)).toIso8601String(),
        'server_now': now.toIso8601String(),
      },
      'update_presence' => () {
        visible = true;
        return {
          'fresh_until': now.add(const Duration(seconds: 90)).toIso8601String(),
        };
      }(),
      'list_nearby' => {
        'items': visible ? [rafi, tuli] : [],
      },
      'list_inbox' => {
        'items': a['kind'] == 'requests'
            ? [
                {
                  'id': 'request',
                  'profile': tuli,
                  'sender': 'tuli',
                  'recipient': 'mina',
                },
              ]
            : [
                {'id': 'chat', 'profile': rafi},
              ],
      },
      'list_messages' => {
        'items': [
          {
            'id': 'm1',
            'sender': 'rafi',
            'body':
                'Hey Mina! Great to meet someone who loves photography too.',
            'created_at': now
                .subtract(const Duration(minutes: 8))
                .toIso8601String(),
          },
          {
            'id': 'm2',
            'sender': 'mina',
            'body': 'Likewise! The light around here is beautiful today. ☀️',
            'created_at': now
                .subtract(const Duration(minutes: 7))
                .toIso8601String(),
          },
          {
            'id': 'm3',
            'sender': 'rafi',
            'body': 'একদম! Have a lovely afternoon.',
            'created_at': now
                .subtract(const Duration(minutes: 6))
                .toIso8601String(),
          },
        ],
        'profile': rafi,
      },
      'list_friends' => {
        'items': a['kind'] == 'requests' ? [] : [rafi, tuli],
      },
      'list_stories' => {
        'items': a['audience'] == 'friends'
            ? [
                {
                  'id': 's1',
                  'author': rafi,
                  'kind': 'text',
                  'audience': 'friends',
                },
                {
                  'id': 's2',
                  'author': tuli,
                  'kind': 'text',
                  'audience': 'friends',
                },
              ]
            : [],
      },
      'open_story' => {
        'id': 's1',
        'author': rafi,
        'kind': 'text',
        'body': 'Slow afternoons.\nGood coffee.\nA little connection.',
        'audience': 'friends',
        'may_capture': true,
        'conversation_id': 'chat',
        'server_now': now.toIso8601String(),
        'authorization_until': now
            .add(const Duration(seconds: 3))
            .toIso8601String(),
        'expires_at': now.add(const Duration(hours: 23)).toIso8601String(),
      },
      _ => {'items': []},
    };
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('P9 ten redesigned screens on Android with synthetic fixtures', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final b = VisualBackend(), c = AppController(b, TestLocation());
    await t.pumpWidget(NearbyApp(c));
    await t.pumpAndSettle();
    // Capture only synthetic test UI. Production capture rules remain unchanged.
    const channel = MethodChannel('nearby/capture');
    await channel.invokeMethod<bool>('enter', {'id': 'p9-visual-fixture'});
    await channel.invokeMethod<void>('protect', {
      'id': 'p9-visual-fixture',
      'value': false,
    });
    await binding.convertFlutterSurfaceToImage();
    Future<void> shot(String name) async {
      await t.pumpAndSettle();
      // Paint out the integration binding's transient test-pointer overlay and
      // let the Android raster surface finish before reading its pixels.
      for (var frame = 0; frame < 3; frame++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      // A prior viewer restores FLAG_SECURE on exit. Relax it again solely for
      // this test's synthetic screen, never in the production entry point.
      await channel.invokeMethod<bool>('enter', {'id': 'p9-visual-fixture'});
      await channel.invokeMethod<void>('protect', {
        'id': 'p9-visual-fixture',
        'value': false,
      });
      await binding.takeScreenshot('P9/$name');
    }

    await shot('01-login');
    await t.ensureVisible(find.text('Create account'));
    await t.tap(find.text('Create account'));
    await shot('02-registration');
    await t.ensureVisible(find.text('Sign in instead'));
    await t.tap(find.text('Sign in instead'));
    await t.pumpAndSettle();
    await c.signIn('visual@example.invalid', 'synthetic-ui-only');
    await t.pumpAndSettle();
    await shot('03-home');
    await c.startVisibility(30);
    c.selectTab(1);
    await shot('04-nearby');
    c.selectTab(2);
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'Your Story'),
      'A small moment.\nA new perspective.',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await shot('05-create');
    c.storyPlaylist = ['s1'];
    c.openPage('story', 's1');
    final storyBody = find.text(
      'Slow afternoons.\nGood coffee.\nA little connection.',
    );
    for (
      var attempt = 0;
      attempt < 200 && storyBody.evaluate().isEmpty;
      attempt++
    ) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(
      storyBody,
      findsOneWidget,
      reason: 'Capture authorized content, not the access gate.',
    );
    await t.tap(find.byTooltip('Pause Story'));
    for (var frame = 0; frame < 3; frame++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await binding.takeScreenshot('P9/06-story-viewer');
    c.back();
    c.selectTab(3);
    await shot('07-messages');
    c.openPage('chat', 'chat');
    await shot('08-conversation');
    c.selectTab(4);
    await shot('09-profile');
    c.openPage('settings');
    await shot('10-settings');
    await channel.invokeMethod<void>('protect', {
      'id': 'p9-visual-fixture',
      'value': true,
    });
    await channel.invokeMethod<void>('exit', {'id': 'p9-visual-fixture'});
    await t.pumpWidget(const SizedBox.shrink());
  });
}
