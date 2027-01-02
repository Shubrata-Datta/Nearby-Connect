// Manual native-IME diagnostic entry point. Synthetic data only; never ship.
// Build this debug target and exercise it with Android's real software keyboard.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:nearby/app/app.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';

import '../test/support/fakes.dart';
import 'p9_visual_test.dart' show VisualBackend;

class KeyboardBackend extends VisualBackend {
  @override
  Future<Json> respond(String operation, Json args) async {
    if (operation == 'list_messages') {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    return super.respond(operation, args);
  }
}

class KeyboardTrace extends WidgetsBindingObserver {
  final watch = Stopwatch()..start();
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint(
      'P9_IME lifecycle=${state.name} ms=${watch.elapsedMilliseconds}',
    );
  }

  @override
  void didChangeMetrics() {
    final inset = WidgetsBinding
        .instance
        .platformDispatcher
        .views
        .first
        .viewInsets
        .bottom;
    debugPrint('P9_IME inset=$inset ms=${watch.elapsedMilliseconds}');
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized().addObserver(KeyboardTrace());
  final controller = AppController(KeyboardBackend(), TestLocation());
  Timer.periodic(const Duration(seconds: 8), (_) {
    unawaited(controller.refresh());
  });
  runApp(NearbyApp(controller));
}
