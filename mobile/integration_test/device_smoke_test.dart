import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby/main.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/capture.dart';
import 'package:nearby/core/location.dart';

import '../test/support/fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('T01 actual device safe bootstrap', (tester) async {
    await tester.pumpWidget(const NearbyBootstrap());
    await tester.pumpAndSettle();
    expect(find.textContaining('Local setup needed'), findsOneWidget);
  });
  testWidgets('T03 T04 actual OS foreground permission gate', (tester) async {
    final backend = TestBackend();
    final c = AppController(backend, DeviceLocation());
    await tester.pumpWidget(NearbyApp(c));
    await tester.pumpAndSettle();
    const granted = bool.fromEnvironment('EXPECT_LOCATION_GRANTED');
    if (granted) {
      expect(c.stage, AppStage.ready);
      expect(backend.calls, isNot(contains('update_presence')));
    } else {
      expect(c.stage, AppStage.location);
      expect(find.byType(NavigationBar), findsNothing);
      expect(backend.calls, isEmpty);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'T26 actual Android secure flag, transition ownership and restoration',
    (tester) async {
      await tester.pumpWidget(const NearbyBootstrap());
      await tester.pumpAndSettle();
      const channel = MethodChannel('nearby/capture');
      final prior = await channel.invokeMethod<bool>('status');
      final first = DeviceCapture(), second = DeviceCapture();
      expect(await first.enter(), true);
      expect(await channel.invokeMethod<bool>('status'), true);
      await first.protect(false);
      expect(await channel.invokeMethod<bool>('status'), false);
      await second.enter();
      await first.exit();
      expect(await channel.invokeMethod<bool>('status'), true);
      await second.protect(false);
      expect(await channel.invokeMethod<bool>('status'), false);
      await second.exit();
      expect(await channel.invokeMethod<bool>('status'), prior);
    },
  );
}
