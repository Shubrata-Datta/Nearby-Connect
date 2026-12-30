import 'dart:async';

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
}

class DeviceLocation implements LocationPort {
  @override
  Stream<void> get changes => Geolocator.getServiceStatusStream().map((_) {});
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
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LocationFix(p.latitude, p.longitude, p.accuracy, p.timestamp);
  }
}
