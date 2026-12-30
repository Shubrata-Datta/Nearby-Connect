import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/core/location.dart';

void main() {
  test(
    'T12 cancel an in-flight device fix and remove the native stream listener',
    () async {
      final stream = StreamController<LocationFix>();
      final location = DeviceLocation(fixes: () => stream.stream);
      final reading = location.current();
      final stopped = expectLater(reading, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      expect(stream.hasListener, true);
      await location.stop();
      await stopped;
      expect(stream.hasListener, false);
      await stream.close();
    },
  );
  test('T04 a single foreground fix releases collection immediately', () async {
    final stream = StreamController<LocationFix>();
    final location = DeviceLocation(fixes: () => stream.stream);
    final reading = location.current();
    await Future<void>.delayed(Duration.zero);
    final fix = LocationFix(0, 0, 20, DateTime.now());
    stream.add(fix);
    expect(await reading, same(fix));
    expect(stream.hasListener, false);
    await stream.close();
  });
}
