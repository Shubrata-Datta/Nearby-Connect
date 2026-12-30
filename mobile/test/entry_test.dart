import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/core/location.dart';

void main() {
  final data =
      jsonDecode(File('../spec/rule_cases.json').readAsStringSync()) as Map;
  final suite =
      (data['suites'] as List).firstWhere((s) => s['id'] == 'G') as Map;
  for (final item in suite['cases'] as List) {
    test('${item['id']} ${item['name']}', () {
      final v = <String, dynamic>{
        ...suite['defaults'] as Map<String, dynamic>,
        ...item['overrides'] as Map<String, dynamic>,
      };
      final state = LocationState(
        v['permission'] == 'while_in_use'
            ? LocationAccess.granted
            : LocationAccess.denied,
        v['services_on'] as bool,
      );
      final expected = item['expected'] as Map;
      expect(state.permitsEntry, expected['main_app']);
      final now = DateTime.utc(2026, 12, 30);
      final fix = LocationFix(0, 0, v['good_fix'] == true ? 20 : 101, now);
      expect(
        state.permitsEntry && fix.usableAt(now),
        expected['location_usable'],
      );
    });
  }
  test(
    'T06 stale future invalid and approximate fixes cannot enter Nearby',
    () {
      final now = DateTime.utc(2026);
      for (final fix in [
        LocationFix(0, 0, 20, now.subtract(const Duration(seconds: 31))),
        LocationFix(0, 0, 20, now.add(const Duration(seconds: 1))),
        LocationFix(91, 0, 20, now),
        LocationFix(0, double.nan, 20, now),
        LocationFix(0, 0, 101, now),
        LocationFix(0, 0, -1, now),
      ]) {
        expect(fix.usableAt(now), false);
      }
    },
  );
}
