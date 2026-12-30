import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:geolocator/geolocator.dart';

enum LocationAccess { unknown, denied, restricted, granted }

class LocationState {
  const LocationState(this.access, this.servicesOn);
  final LocationAccess access;
  final bool servicesOn;
  bool get permitsEntry => access == LocationAccess.granted && servicesOn;
}

class LocationFix {
  const LocationFix(this.latitude, this.longitude, this.accuracy, this.time);
  final double latitude, longitude, accuracy;
  final DateTime time;
  bool usableAt(DateTime now) =>
      latitude.isFinite &&
      longitude.isFinite &&
      accuracy.isFinite &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180 &&
      accuracy >= 0 &&
      accuracy <= 100 &&
      !time.isAfter(now) &&
      now.difference(time) <= const Duration(seconds: 30);
}

abstract class LocationPort {
  Stream<void> get changes => const Stream.empty();
  Future<LocationState> inspect();
  Future<void> request();
  Future<void> appSettings();
  Future<void> locationSettings();
  Future<LocationFix> current();
  Future<void> stop() async {}
}

class DeviceLocation implements LocationPort {
  DeviceLocation({Stream<LocationFix> Function()? fixes})
    : _fixes = fixes ?? _deviceFixes;
  final Stream<LocationFix> Function() _fixes;
  StreamSubscription<LocationFix>? _reading;
  Completer<LocationFix>? _pending;
  static Stream<LocationFix> _deviceFixes() => Geolocator.getPositionStream(
    // The fused provider can open Google's settings-resolution activity even
    // after permission and device location are enabled. Collect a foreground
    // native fix without silently starting another settings/consent flow.
    locationSettings: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
          )
        : const LocationSettings(accuracy: LocationAccuracy.high),
  ).map((p) => LocationFix(p.latitude, p.longitude, p.accuracy, p.timestamp));
  @override
  Stream<void> get changes {
    try {
      return Geolocator.getServiceStatusStream().map((_) {});
    } catch (_) {
      return const Stream.empty();
    }
  }

  @override
  Future<LocationState> inspect() async {
    final p = await Geolocator.checkPermission();
    final access = switch (p) {
      LocationPermission.always ||
      LocationPermission.whileInUse => LocationAccess.granted,
      LocationPermission.deniedForever => LocationAccess.restricted,
      LocationPermission.denied => LocationAccess.denied,
      _ => LocationAccess.unknown,
    };
    return LocationState(access, await Geolocator.isLocationServiceEnabled());
  }

  @override
  Future<void> request() async {
    await Geolocator.requestPermission();
  }

  @override
  Future<void> appSettings() async {
    await Geolocator.openAppSettings();
  }

  @override
  Future<void> locationSettings() async {
    await Geolocator.openLocationSettings();
  }

  @override
  Future<LocationFix> current() async {
    await stop();
    final pending = Completer<LocationFix>();
    _pending = pending;
    _reading = _fixes().listen(
      (fix) {
        if (!pending.isCompleted) {
          pending.complete(fix);
        }
      },
      onError: (Object error) {
        if (!pending.isCompleted) {
          pending.completeError(error);
        }
      },
    );
    try {
      return await pending.future.timeout(const Duration(seconds: 15));
    } finally {
      if (identical(_pending, pending)) {
        _pending = null;
        final reading = _reading;
        _reading = null;
        await reading?.cancel();
      }
    }
  }

  @override
  Future<void> stop() async {
    final pending = _pending, reading = _reading;
    _pending = null;
    _reading = null;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(StateError('Location reading stopped'));
    }
    await reading?.cancel();
  }
}
