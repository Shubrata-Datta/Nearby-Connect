import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/capture.dart';
import 'package:nearby/features/stories/story_controller.dart';

import 'support/fakes.dart';

class TestCapture implements CapturePort {
  final events = <String>[];
  @override
  Future<bool> enter() async {
    events.add('enter-protected');
    return true;
  }

  @override
  Future<void> protect(bool value) async {
    events.add('protect:$value');
  }

  @override
  Future<void> exit() async {
    events.add('restore');
  }
}

Json lease({bool friend = false}) {
  final now = DateTime.now().toUtc();
  return {
    'id': 'story',
    'body': 'private story',
    'may_capture': friend,
    'server_now': now.toIso8601String(),
    'authorization_until': now
        .add(const Duration(seconds: 3))
        .toIso8601String(),
  };
}

void main() {
  test('T25 T26 protect before content, restrict chat-only, allow friend and restore on exit', () async {
    final backend = TestBackend(), capture = TestCapture();
    backend.handler = (op, a) async => lease();
    final c = StoryController(backend, capture);
    await c.open('story');
    expect(c.story, isNotNull);
    expect(capture.events.first, 'enter-protected');
    expect(capture.events, isNot(contains('protect:false')));
    backend.handler = (op, a) async => lease(friend: true);
    await c.validate();
    expect(capture.events.last, 'protect:false');
    c.obscure();
    expect(c.story, isNull);
    expect(capture.events.last, 'protect:true');
    await c.close();
    expect(capture.events.last, 'restore');
    c.dispose();
  });
  test(
    'T26 unknown authorization and delayed old result remain covered',
    () async {
      final backend = TestBackend(), capture = TestCapture();
      final slow = Completer<Json>();
      backend.handler = (op, a) => slow.future;
      final c = StoryController(backend, capture);
      final opening = c.open('story');
      await Future<void>.delayed(Duration.zero);
      expect(c.story, isNull);
      c.obscure();
      slow.complete(lease(friend: true));
      await opening;
      expect(c.story, isNull);
      expect(capture.events, isNot(contains('protect:false')));
      await c.close();
      c.dispose();
    },
  );
}
