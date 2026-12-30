import 'dart:async';

import 'package:nearby/core/backend.dart';
import 'package:nearby/core/location.dart';

class TestBackend extends Backend {
  String? id = 'mina';
  Json profile = {'id': 'mina', 'display_name': 'মিনা', 'onboarded': true};
  final events = StreamController<void>.broadcast();
  final calls = <String>[];
  Future<Json> Function(String, Json)? handler;
  @override
  String? get userId => id;
  @override
  bool get recovering => false;
  @override
  Stream<void> get authChanges => events.stream;
  @override
  bool tokenRefreshOnly = false;
  @override
  Future<Json> call(String op, [Json a = const {}]) async {
    calls.add(op);
    return handler != null
        ? handler!(op, a)
        : op == 'bootstrap'
        ? profile
        : {};
  }

  @override
  Future<void> signIn(String e, String p) async {
    id = 'mina';
  }

  @override
  Future<void> signOut() async {
    id = null;
  }

  @override
  Future<void> register(String e, String p) async {}
  @override
  Future<void> recover(String e) async {}
  @override
  Future<void> verify(String e, String t, {bool recovery = false}) async {}
  @override
  Future<void> password(String p) async {}
  @override
  Future<void> subscribe(void Function() refresh) async {}
  @override
  Future<void> unsubscribe() async {}
}

class TestLocation extends LocationPort {
  LocationState state = const LocationState(LocationAccess.granted, true);
  int requests = 0, readings = 0;
  LocationFix? reading;
  @override
  Future<LocationState> inspect() async => state;
  @override
  Future<void> request() async {
    requests++;
  }

  @override
  Future<void> appSettings() async {}
  @override
  Future<void> locationSettings() async {}
  @override
  Future<LocationFix> current() async {
    readings++;
    return reading ?? LocationFix(0, 0, 20, DateTime.now());
  }
}
