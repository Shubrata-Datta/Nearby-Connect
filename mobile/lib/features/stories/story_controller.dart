import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/backend.dart';
import '../../core/capture.dart';

class StoryController extends ChangeNotifier {
  StoryController(this.backend, this.capture);
  final Backend backend;
  final CapturePort capture;
  Json? story;
  String? id, error;
  bool paused = false;
  bool inhibited = false;
  bool supported = false;
  bool _entered = false, _disposed = false, _loading = false;
  int _epoch = 0;
  Timer? _refresh, _lease;
  Future<void> open(String storyId) async {
    final epoch = ++_epoch;
    story = null;
    error = null;
    id = storyId;
    notifyListeners();
    supported = await capture.enter();
    _entered = true;
    if (_disposed) {
      await capture.exit();
      return;
    }
    if (epoch != _epoch) return;
    _refresh?.cancel();
    _refresh = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(validate(cover: false)),
    );
    await validate();
  }

  void obscure() {
    ++_epoch;
    story = null;
    _lease?.cancel();
    unawaited(
      capture.protect(true).catchError((_) {
        /* Content is already covered. */
      }),
    );
    if (!_disposed) notifyListeners();
  }

  Future<void> validate({bool cover = true}) async {
    if (_disposed || paused || inhibited || id == null || _loading) return;
    _loading = true;
    if (cover) obscure();
    final epoch = _epoch;
    final elapsed = Stopwatch()..start();
    try {
      await capture.protect(true);
      final result = await backend.call('open_story', {'story_id': id});
      if (_disposed || epoch != _epoch || paused || inhibited) return;
      if (result['may_capture'] != true && !supported) {
        error = 'Restricted Stories require a supported phone.';
        return;
      }
      final server = DateTime.parse(result['server_now'] as String);
      final lease =
          DateTime.parse(result['authorization_until'] as String)
              .difference(server) -
          elapsed.elapsed;
      if (lease <= Duration.zero) return;
      await capture.protect(result['may_capture'] != true);
      if (_disposed || epoch != _epoch || paused || inhibited) {
        await capture.protect(true);
        return;
      }
      story = result;
      error = null;
      _lease?.cancel();
      _lease = Timer(lease, obscure);
    } on ApiFailure catch (e) {
      if (epoch == _epoch) {
        obscure();
        error = e.message;
      }
    } catch (_) {
      if (epoch == _epoch) {
        obscure();
        error = 'Story unavailable. Please retry.';
      }
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> setPaused(bool value) async {
    paused = value;
    obscure();
    if (!value) await validate();
  }

  Future<void> setInhibited(bool value) async {
    if (inhibited == value) return;
    inhibited = value;
    obscure();
    if (!value) await validate();
  }

  Future<void> close() async {
    if (_disposed) return;
    _disposed = true;
    ++_epoch;
    story = null;
    _refresh?.cancel();
    _lease?.cancel();
    await capture.protect(true);
    if (_entered) await capture.exit();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
