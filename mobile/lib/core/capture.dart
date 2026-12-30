import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

abstract class CapturePort {
  Future<bool> enter();
  Future<void> protect(bool value);
  Future<void> exit();
}

class DeviceCapture implements CapturePort {
  final String _id = const Uuid().v4();
  static const channel = MethodChannel('nearby/capture');
  @override
  Future<bool> enter() async {
    try {
      return await channel.invokeMethod<bool>('enter', {'id': _id}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> protect(bool value) async {
    try {
      await channel.invokeMethod<void>('protect', {'id': _id, 'value': value});
    } on MissingPluginException {
      /* Unsupported targets cannot show restricted content. */
    }
  }

  @override
  Future<void> exit() async {
    try {
      await channel.invokeMethod<void>('exit', {'id': _id});
    } on MissingPluginException {
      /* No platform state was changed. */
    }
  }
}
