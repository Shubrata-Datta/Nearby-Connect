import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../test/support/fakes.dart';

// Explicitly run against the disposable stack. Only the location adapter is
// synthetic; Auth, RPC, session checks and Realtime use the production adapter.
void main() {
  test('Flutter adapter and controller use the real local stack', () async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const enabled = bool.fromEnvironment('LIVE_SERVICE_TEST');
    if (!enabled || !['127.0.0.1', 'localhost'].contains(Uri.parse(url).host)) {
      throw StateError('Explicit disposable loopback service config required');
    }
    final clients = [SupabaseClient(url, key), SupabaseClient(url, key)];
    final backends = clients.map(SupabaseBackend.new).toList();
    final controllers = [
      AppController(backends[0], TestLocation()),
      AppController(backends[1], TestLocation()),
    ];
    try {
      for (var i = 0; i < clients.length; i++) {
        await backends[i].signIn(
          i == 0 ? 'mina@example.invalid' : 'rafi@example.invalid',
          'Nearby-Synthetic!2026',
        );
        await controllers[i].start();
        // GoTrue emits its initial session asynchronously. A newer entry check
        // may supersede start(); wait for that check's foreground fix as well.
        final deadline = DateTime.now().add(const Duration(seconds: 15));
        while ((controllers[i].stage == AppStage.checking ||
                controllers[i].fix == null) &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        expect(controllers[i].stage, AppStage.ready);
        expect(controllers[i].fix, isNotNull);
        expect(controllers[i].visible, false);
        expect(controllers[i].nearbyCards, isEmpty);
      }
      expect(controllers.first.me?['display_name'], 'মিনা');
      var tokenRefreshResets = 0;
      void trackRefresh() {
        if (controllers.first.stage == AppStage.checking) tokenRefreshResets++;
      }

      controllers.first.addListener(trackRefresh);
      try {
        await clients.first.auth.refreshSession();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(
          tokenRefreshResets,
          0,
          reason: 'Same-account token rotation preserves active screens',
        );
      } finally {
        controllers.first.removeListener(trackRefresh);
      }
      for (final controller in controllers) {
        await controller.startVisibility(15);
        expect(controller.visible, true, reason: controller.notice);
      }
      await controllers.first.refreshDiscovery();
      expect(
        controllers.first.nearbyCards.any(
          (card) => card['id'] == backends[1].userId,
        ),
        true,
      );
      final request = await backends[0].call('request_chat', {
        'target': backends[1].userId,
      });
      final chat = await backends[1].call('respond_chat', {
        'request_id': request['request_id'],
        'action': 'accept',
      });
      const body = 'হ্যালো @fictional https://example.invalid';
      final args = {
        'conversation_id': chat['conversation_id'],
        'client_id': const Uuid().v4(),
        'body': body,
      };
      final sent = await backends[0].call('send_message', args);
      expect((await backends[0].call('send_message', args))['id'], sent['id']);
      final messages = await backends[1].call('list_messages', {
        'conversation_id': chat['conversation_id'],
      });
      expect((messages['items'] as List).single['body'], body);
      await controllers[1].stopPresence(cancel: true);
      await controllers.first.refreshDiscovery();
      expect(controllers.first.nearbyCards, isEmpty);
      await controllers.first.signOut();
      final signedOutBy = DateTime.now().add(const Duration(seconds: 15));
      while (controllers.first.stage == AppStage.checking &&
          DateTime.now().isBefore(signedOutBy)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(controllers.first.me, isNull);
      expect(controllers.first.nearbyCards, isEmpty);
      expect(controllers.first.stage, AppStage.signedOut);
    } finally {
      for (var i = 0; i < controllers.length; i++) {
        await controllers[i].stopPresence(cancel: true);
        controllers[i].dispose();
        await backends[i].unsubscribe();
        await clients[i].dispose();
      }
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
