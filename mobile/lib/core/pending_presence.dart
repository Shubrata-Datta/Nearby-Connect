import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';

abstract class PendingPresence {
  Future<Json?> read(String user);
  Future<void> write(String user, Json? value);
}

class MemoryPendingPresence implements PendingPresence {
  final values = <String, Json>{};
  @override
  Future<Json?> read(String user) async => values[user];
  @override
  Future<void> write(String user, Json? value) async {
    if (value == null) {
      values.remove(user);
    } else {
      values[user] = value;
    }
  }
}

class DevicePendingPresence implements PendingPresence {
  final preferences = SharedPreferencesAsync();
  @override
  Future<Json?> read(String user) async {
    final raw = await preferences.getString('nearby.pending.$user');
    return raw == null ? null : jsonDecode(raw) as Json;
  }

  @override
  Future<void> write(String user, Json? value) async {
    if (value == null) {
      await preferences.remove('nearby.pending.$user');
    } else {
      await preferences.setString('nearby.pending.$user', jsonEncode(value));
    }
  }
}
