import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';

import 'support/fakes.dart';

void main() {
  test(
    'P8 token rotation preserves ready state but rechecks account access',
    () async {
      final backend = TestBackend()..tokenRefreshOnly = true;
      final controller = AppController(backend, TestLocation());
      addTearDown(controller.dispose);
      await controller.start();
      final stages = <AppStage>[];
      controller.addListener(() => stages.add(controller.stage));
      backend.events.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, AppStage.ready);
      expect(stages.contains(AppStage.checking), false);
      expect(controller.me?['id'], 'mina');
      backend.handler = (op, _) async {
        if (op == 'bootstrap') throw const ApiFailure('AUTH_REQUIRED');
        return {};
      };
      backend.events.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.stage, AppStage.unavailable);
      expect(controller.me, isNull);
    },
  );
  test(
    'P8 token event cannot skip the full gate when the account changes',
    () async {
      final backend = TestBackend()..tokenRefreshOnly = true;
      final controller = AppController(backend, TestLocation());
      addTearDown(controller.dispose);
      await controller.start();
      final generation = controller.generation;
      backend.id = 'rafi';
      backend.profile = {
        'id': 'rafi',
        'display_name': 'Synthetic Rafi',
        'onboarded': true,
      };
      backend.events.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.generation, greaterThan(generation));
      expect(controller.stage, AppStage.ready);
      expect(controller.me?['id'], 'rafi');
    },
  );
}
