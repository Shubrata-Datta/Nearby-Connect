import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/api_panel.dart';
import 'package:nearby/core/backend.dart';

import 'support/fakes.dart';

void main() {
  for (final change in ['account', 'request']) {
    testWidgets('Retained API form cannot cross a changed $change', (t) async {
      final backend = TestBackend(),
          oldRequest = Completer<Json>(),
          newRequest = Completer<Json>();
      var calls = 0;
      backend.handler = (operation, args) async {
        calls++;
        if (calls == 1) return {'marker': 'old private content'};
        return calls == 2 ? oldRequest.future : newRequest.future;
      };
      final c = AppController(backend, TestLocation());
      addTearDown(c.dispose);
      Widget host(String target) => MaterialApp(
        home: Scaffold(
          body: ApiPanel(
            c: c,
            operation: 'scoped_test_read',
            args: {'target': target},
            builder: (data) => Text(data['marker'] as String),
          ),
        ),
      );
      await t.pumpWidget(host('first'));
      await t.pumpAndSettle();
      expect(find.text('old private content'), findsOneWidget);
      c.revision++;
      await t.pumpWidget(host('first'));
      await t.pump();
      if (change == 'account') backend.id = 'rafi';
      await t.pumpWidget(host(change == 'request' ? 'second' : 'first'));
      await t.pump();
      expect(find.text('old private content'), findsNothing);
      oldRequest.complete({'marker': 'late stale response'});
      await t.pump();
      expect(find.text('late stale response'), findsNothing);
      newRequest.complete({'marker': 'new authorized content'});
      await t.pumpAndSettle();
      expect(find.text('new authorized content'), findsOneWidget);
      expect(find.text('old private content'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
