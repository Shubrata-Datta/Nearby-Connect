import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/core/config.dart';
import 'package:nearby/main.dart';

void main() {
  test('T01 missing or secret configuration fails closed', () {
    expect(const AppConfig('', '').isValid, isFalse);
    expect(const AppConfig('x', 'public').isValid, isFalse);
    expect(
      const AppConfig('http://localhost:54321', 'sb_secret_x').isValid,
      isFalse,
    );
    expect(
      const AppConfig('http://localhost:54321', 'local-public').isValid,
      isTrue,
    );
  });
  testWidgets('T01 unconfigured app has a safe setup screen', (tester) async {
    await tester.pumpWidget(const NearbyBootstrap());
    expect(find.textContaining('Local setup needed'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
