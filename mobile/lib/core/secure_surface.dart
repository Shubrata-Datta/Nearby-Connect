import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'capture.dart';

class SecureSurface extends StatefulWidget {
  const SecureSurface({super.key, required this.child});
  final Widget child;
  @override
  State<SecureSurface> createState() => _SecureSurfaceState();
}

class _SecureSurfaceState extends State<SecureSurface> {
  final capture = DeviceCapture();
  bool ready = false;
  @override
  void initState() {
    super.initState();
    unawaited(enter());
  }

  Future<void> enter() async {
    final supported = await capture.enter();
    if (!mounted) {
      await capture.exit();
      return;
    }
    setState(() => ready = supported);
  }

  @override
  void dispose() {
    unawaited(capture.exit());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ready
      ? widget.child
      : const Text(
          'Protected review requires a supported phone. iPhone screenshot limits still apply.',
        );
}
