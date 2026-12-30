import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/pending_presence.dart';
import 'package:nearby/core/location.dart';

import 'support/fakes.dart';

void main() {
  test(
    'T14 upload outage stays distinct from an inaccurate sensor fix',
    () async {
      final b = TestBackend(), l = TestLocation();
      final now = DateTime.now().toUtc();
      b.handler = (op, a) async => throw const ApiFailure('NETWORK');
      l.reading = LocationFix(0, 0, 20, now);
      final c = AppController(b, l)
        ..stage = AppStage.ready
        ..locationState = const LocationState(LocationAccess.granted, true)
        ..visibilityId = 'session'
        ..visibleUntil = now.add(const Duration(minutes: 15));
      await expectLater(c.refreshFix(), throwsA(isA<ApiFailure>()));
      expect(c.fix, isNotNull);
      expect(c.discoveryState, 'offline');
      expect(c.nearbyCards, isEmpty);
      c.dispose();
    },
  );
  test(
    'T12 valid foreground fixes upload every 30 seconds and stop in background',
    () async {
      final b = TestBackend(), l = TestLocation();
      var now = DateTime.now().toUtc();
      b.handler = (op, a) async => op == 'update_presence'
          ? {
              'fresh_until': now
                  .add(const Duration(seconds: 90))
                  .toIso8601String(),
            }
          : {'items': []};
      final expiry = now.add(const Duration(minutes: 15));
      final c = AppController(b, l, now: () => now)
        ..stage = AppStage.ready
        ..locationState = const LocationState(LocationAccess.granted, true)
        ..visibilityId = 'session'
        ..visibleUntil = expiry;
      l.reading = LocationFix(0, 0, 20, now);
      await c.refreshFix();
      expect(b.calls.where((op) => op == 'update_presence').length, 1);
      for (var second = 1; second < 30; second++) {
        now = now.add(const Duration(seconds: 1));
        await c.tick();
      }
      expect(l.readings, 1);
      now = now.add(const Duration(seconds: 1));
      l.reading = LocationFix(0, 0, 20, now);
      await c.tick();
      expect(l.readings, 2);
      expect(b.calls.where((op) => op == 'update_presence').length, 2);
      expect(c.visibleUntil, expiry);
      await c.setForeground(false);
      now = now.add(const Duration(minutes: 1));
      await c.tick();
      expect(l.readings, 2);
      expect(b.calls.where((op) => op == 'update_presence').length, 2);
      c.dispose();
    },
  );
  test('T12 hidden location never uploads; chosen duration is not extended by refresh', () async {
    final b = TestBackend(), l = TestLocation();
    final now = DateTime.now().toUtc();
    b.handler = (op, a) async => switch (op) {
      'bootstrap' => b.profile,
      'start_visibility' => {
        'session_id': 'session',
        'until_at': now.add(const Duration(minutes: 15)).toIso8601String(),
        'sequence': 0,
        'server_now': now.toIso8601String(),
      },
      'update_presence' => {
        'fresh_until': now.add(const Duration(seconds: 90)).toIso8601String(),
      },
      'list_nearby' => {'items': []},
      _ => {},
    };
    final c = AppController(b, l);
    await c.start();
    expect(b.calls, isNot(contains('update_presence')));
    await c.startVisibility(15);
    final expiry = c.visibleUntil;
    await c.refreshFix();
    expect(c.visibleUntil, expiry);
    expect(b.calls.where((x) => x == 'start_visibility').length, 1);
    await c.stopPresence(cancel: true);
    expect(c.visible, false);
    c.dispose();
  });
  test(
    'T13 offline cancellation is durable and flushed before the next upload',
    () async {
      final b = TestBackend(),
          l = TestLocation(),
          store = MemoryPendingPresence();
      var offline = true;
      b.handler = (op, a) async {
        if (op == 'end_visibility' && offline) {
          throw const ApiFailure('NETWORK');
        }
        return {};
      };
      final c = AppController(b, l, pending: store)
        ..visibilityId = 'old'
        ..visibleUntil = DateTime.now().add(const Duration(minutes: 30));
      await c.stopPresence(cancel: true);
      expect(c.visible, false);
      expect(c.removalPending, true);
      expect((await store.read('mina'))?['operation'], 'end_visibility');
      offline = false;
      await c.flushPresence();
      expect(await store.read('mina'), null);
      expect(c.removalPending, false);
      c.dispose();
    },
  );
}
