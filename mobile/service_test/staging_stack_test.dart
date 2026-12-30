import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../test/support/fakes.dart';

void main() {
  test('P8 production Flutter adapter uses verified hosted staging', () async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const enabled = bool.fromEnvironment('STAGING_SERVICE_TEST');
    if (!enabled || url != 'https://egipltbwzuxlfkbajwlj.supabase.co') {
      throw StateError('Explicit verified staging test settings required');
    }
    const emails = [
      String.fromEnvironment('TEST_EMAIL_1'),
      String.fromEnvironment('TEST_EMAIL_2'),
    ];
    const passwords = [
      String.fromEnvironment('TEST_PASSWORD_1'),
      String.fromEnvironment('TEST_PASSWORD_2'),
    ];
    final clients = [SupabaseClient(url, key), SupabaseClient(url, key)];
    final backends = clients.map(SupabaseBackend.new).toList();
    final controllers = [
      for (final backend in backends) AppController(backend, TestLocation()),
    ];
    try {
      for (var i = 0; i < controllers.length; i++) {
        await backends[i].signIn(emails[i], passwords[i]);
        await controllers[i].start();
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while ((controllers[i].stage == AppStage.checking ||
                controllers[i].fix == null) &&
            DateTime.now().isBefore(deadline)) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
        expect(controllers[i].stage, AppStage.ready);
        expect(controllers[i].visible, false);
        await controllers[i].startVisibility(15);
        expect(controllers[i].visible, true, reason: controllers[i].notice);
      }
      var tokenRefreshResets = 0;
      void trackRefresh() {
        if (controllers.first.stage == AppStage.checking) tokenRefreshResets++;
      }

      controllers.first.addListener(trackRefresh);
      try {
        await clients.first.auth.refreshSession();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(
          tokenRefreshResets,
          0,
          reason: 'Refreshing the same account token must preserve active screens and unsent drafts',
        );
      } finally {
        controllers.first.removeListener(trackRefresh);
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
      final args = {
        'conversation_id': chat['conversation_id'],
        'client_id': const Uuid().v4(),
        'body': 'হ্যালো @fictional',
      };
      final message = await backends[0].call('send_message', args);
      expect(
        (await backends[0].call('send_message', args))['id'],
        message['id'],
      );
      final messages = await backends[1].call('list_messages', {
        'conversation_id': chat['conversation_id'],
      });
      expect((messages['items'] as List).single['id'], message['id']);
      await controllers[1].stopPresence(cancel: true);
      await controllers.first.refreshDiscovery();
      expect(
        controllers.first.nearbyCards.any(
          (card) => card['id'] == backends[1].userId,
        ),
        false,
      );
      await controllers.first.signOut();
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (controllers.first.stage == AppStage.checking &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(controllers.first.stage, AppStage.signedOut);
      expect(controllers.first.me, isNull);
    } finally {
      for (var i = 0; i < controllers.length; i++) {
        await controllers[i].stopPresence(cancel: true);
        controllers[i].dispose();
        await clients[i].dispose();
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
