import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await integrationDriver(
    onScreenshot:
        (String name, List<int> bytes, [Map<String, Object?>? args]) async {
          if (!RegExp(r'^P9/[0-9]{2}-[a-z-]+$').hasMatch(name)) {
            throw StateError('Unexpected screenshot path');
          }
          final file = File('../evidence/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes);
          return true;
        },
  );
}
