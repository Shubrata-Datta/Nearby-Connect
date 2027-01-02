import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'backend.dart';

abstract class GalleryPort {
  Future<XFile?> pick(String kind);
  Future<XFile?> recover();
}

class DeviceGallery implements GalleryPort {
  final ImagePicker picker = ImagePicker();
  @override
  Future<XFile?> pick(String kind) => kind == 'video'
      ? picker.pickVideo(
          source: ImageSource.gallery,
          maxDuration: const Duration(seconds: 15),
        )
      : picker.pickImage(
          source: ImageSource.gallery,
          requestFullMetadata: false,
        );
  @override
  Future<XFile?> recover() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final result = await picker.retrieveLostData();
    if (result.exception != null) throw const ApiFailure('PICKER_FAILED');
    return result.files?.firstOrNull;
  }
}

abstract class PickerStore {
  Future<Json?> read();
  Future<void> write(Json? value);
}

class MemoryPickerStore implements PickerStore {
  Json? value;
  @override
  Future<Json?> read() async => value;
  @override
  Future<void> write(Json? value) async {
    this.value = value;
  }
}

class DevicePickerStore implements PickerStore {
  static const key = 'nearby.pending.gallery.v1';
  @override
  Future<Json?> read() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    try {
      return raw == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(Json? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(value));
    }
  }
}

class MediaDraft {
  String text = '', audience = 'friends', kind = 'text';
  XFile? file;
  String clientId = const Uuid().v4(), mediaId = const Uuid().v4();
  String? assetId, storyId, error;
  bool locked = false, ready = false, working = false;
  bool commitStarted = false;
  double? progress;
  String phase = '';
}

/// Account-owned memory survives widget disposal. Only an expiring picker intent
/// (no text, bytes or file path) is persisted for Android lost-data recovery.
class Drafts extends ChangeNotifier {
  Drafts(
    this.backend, {
    GalleryPort? gallery,
    PickerStore? store,
    Future<void> Function(Duration)? retryDelay,
  }) : gallery = gallery ?? DeviceGallery(),
       store = store ?? MemoryPickerStore(),
       retryDelay = retryDelay ?? Future<void>.delayed;
  final Backend backend;
  final GalleryPort gallery;
  final PickerStore store;
  final Future<void> Function(Duration) retryDelay;
  bool Function() allowed = () => true;
  MediaDraft story = MediaDraft(), avatar = MediaDraft()..kind = 'photo';
  String? owner, session;
  int _epoch = 0;
  bool _picking = false, _recovered = false, _disposed = false;
  String? recoveredPurpose;
  void changed() {
    if (!_disposed) notifyListeners();
  }

  void identify(String? user, String? identity) {
    if (owner == user && session == identity) return;
    final hadOwner = owner != null;
    ++_epoch;
    owner = user;
    session = identity;
    story = MediaDraft();
    avatar = MediaDraft()..kind = 'photo';
    recoveredPurpose = null;
    // Startup may have a pending intent. A live account transition must erase it.
    if (hadOwner || user == null) {
      // Local storage failure must not reopen account-owned state or cause an
      // unhandled asynchronous error during an authentication transition.
      store.write(null).catchError((Object _) {});
      _recovered = true;
    }
    changed();
  }

  Future<void> clear() async {
    ++_epoch;
    owner = null;
    session = null;
    story = MediaDraft();
    avatar = MediaDraft()..kind = 'photo';
    recoveredPurpose = null;
    _recovered = true;
    changed();
    await store.write(null);
  }

  bool current(int epoch, String? user) =>
      epoch == _epoch && owner == user && backend.userId == user;
  MediaDraft draft(String purpose) => purpose == 'avatar' ? avatar : story;
  Future<void> accept(MediaDraft target, XFile file, String kind) async {
    final length = await file.length();
    if (length < 1 || length > (kind == 'video' ? 26214400 : 8388608)) {
      throw const ApiFailure('FILE_TOO_LARGE');
    }
    final mime = mimeFor(file);
    if (kind == 'video'
        ? !mime.startsWith('video/')
        : !mime.startsWith('image/')) {
      throw const ApiFailure('UNSUPPORTED_MEDIA');
    }
    target.file = file;
    target.kind = kind;
    target.assetId = null;
    target.mediaId = const Uuid().v4();
    target.ready = false;
    target.error = null;
  }

  Future<void> pick(String purpose, String kind) async {
    final user = backend.userId, epoch = _epoch, target = draft(purpose);
    if (_picking ||
        user == null ||
        owner != user ||
        target.locked ||
        target.working) {
      return;
    }
    _picking = true;
    final request = const Uuid().v4();
    try {
      await store.write({
        'owner': user,
        'session': session,
        'purpose': purpose,
        'kind': kind,
        'audience': target.audience,
        'request': request,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
      final file = await gallery.pick(kind);
      if (!current(epoch, user) || file == null) return;
      await accept(target, file, kind);
    } on ApiFailure catch (e) {
      if (current(epoch, user)) target.error = e.message;
    } catch (_) {
      if (current(epoch, user)) {
        target.error = 'Could not open this file. Please choose another.';
      }
    } finally {
      final saved = await store.read();
      if (saved?['request'] == request) await store.write(null);
      _picking = false;
      changed();
    }
  }

  Future<void> recover() async {
    if (_recovered || _picking || owner == null) return;
    _recovered = true;
    final epoch = _epoch, user = owner, intent = await store.read();
    if (intent == null) return;
    try {
      final at = DateTime.tryParse(intent['at'] as String? ?? '');
      final allowed =
          session != null &&
          intent['owner'] == owner &&
          intent['session'] == session &&
          at != null &&
          DateTime.now().difference(at) >= Duration.zero &&
          DateTime.now().difference(at) < const Duration(hours: 1) &&
          ['story', 'avatar'].contains(intent['purpose']) &&
          ['photo', 'video'].contains(intent['kind']);
      // Drain Android's result even when intent ownership fails; never reuse it later.
      final file = await gallery.recover();
      if (!allowed || !current(epoch, user) || file == null) return;
      final purpose = intent['purpose'] as String, target = draft(purpose);
      target.audience = intent['audience'] == 'nearby' ? 'nearby' : 'friends';
      await accept(target, file, intent['kind'] as String);
      recoveredPurpose = purpose;
    } catch (_) {
      if (current(epoch, user)) story.error = 'The interrupted selection could not be recovered. Choose the file again.';
    } finally {
      await store.write(null);
      changed();
    }
  }

  static String mimeFor(XFile file) =>
      switch (file.name.toLowerCase().split('.').last) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'jpg' || 'jpeg' => 'image/jpeg',
        'mp4' => 'video/mp4',
        'mov' => 'video/quicktime',
        _ => throw const ApiFailure('UNSUPPORTED_MEDIA'),
      };
  Future<void> share({bool profile = false}) async {
    final target = profile ? avatar : story, user = owner, epoch = _epoch;
    if (target.working ||
        user == null ||
        backend.userId != user ||
        !allowed()) {
      return;
    }
    if (target.file == null && (profile || target.text.trim().isEmpty)) {
      throw const ApiFailure('INVALID_INPUT');
    }
    target.working = true;
    target.error = null;
    target.locked = true;
    changed();
    void check() {
      if (!current(epoch, user)) throw const ApiFailure('AUTH_REQUIRED');
      if (!allowed()) throw const ApiFailure('APP_PAUSED');
    }

    try {
      if (target.file != null) {
        target.phase = 'Uploading';
        changed();
        final file = target.file!,
            mime = mimeFor(file),
            bytes = await file.readAsBytes();
        check();
        if (!target.ready) {
          for (var attempt = 1; attempt <= 3; attempt++) {
            check();
            // A timed-out response may have completed. Reuse the same ID and ask
            // the server before resending; never create another asset or Story.
            final asset = await backend.call('begin_media', {
              'client_id': target.mediaId,
              'kind': target.kind,
              'mime': mime,
              'bytes': bytes.length,
              if (profile) 'purpose': 'avatar',
            });
            check();
            target.assetId = asset['id'] as String;
            if (asset['state'] != 'ready') {
              try {
                await backend.uploadMedia(target.assetId!, bytes, mime, (v) {
                  if (!current(epoch, user)) return;
                  target.progress = v;
                  target.phase = v >= 1
                      ? 'Processing securely. The first upload may take longer'
                      : 'Uploading (attempt $attempt of 3)';
                  changed();
                });
              } on ApiFailure catch (e) {
                if (e.code != 'MEDIA_RETRYABLE' || attempt == 3) rethrow;
                check();
                target.progress = null;
                target.phase =
                    'Media service may be waking up. Retrying (${attempt + 1} of 3)';
                changed();
                await retryDelay(Duration(seconds: attempt * 5));
                check();
                continue;
              }
              check();
            }
            target.ready = true;
            break;
          }
        }
      } else if (profile || target.text.trim().isEmpty) {
        throw const ApiFailure('INVALID_INPUT');
      }
      check();
      target.phase = profile ? 'Saving photo' : 'Sharing';
      changed();
      if (profile) {
        await backend.call('save_avatar', {'asset_id': target.assetId});
        check();
        avatar = MediaDraft()..kind = 'photo';
      } else {
        if (target.storyId == null) {
          target.commitStarted = true;
          final data = await backend.call(
            target.file == null ? 'create_draft' : 'attach_media_draft',
            {
              'client_id': target.clientId,
              'audience': target.audience,
              if (target.file == null) ...{
                'kind': 'text',
                'body': target.text,
              } else
                'asset_id': target.assetId,
            },
          );
          check();
          target.storyId = data['id'] as String;
        }
        await backend.call('publish_story', {'story_id': target.storyId});
        check();
        story = MediaDraft();
      }
    } on ApiFailure catch (e) {
      if (current(epoch, user)) target.error = e.message;
      rethrow;
    } catch (_) {
      if (current(epoch, user)) {
        target.error = 'Sharing did not finish. Retry this same draft.';
      }
      rethrow;
    } finally {
      target.working = false;
      target.progress = null;
      changed();
    }
  }

  Future<void> discard({bool profile = false}) async {
    final target = profile ? avatar : story, user = owner, epoch = _epoch;
    if (target.working || user == null) return;
    // Resolve an ambiguous publish by idempotent draft ID, then delete it. Never
    // merely unlock a timed-out post and risk producing a second Story.
    if (!profile && target.commitStarted && target.storyId == null) {
      final data = await backend.call(
        target.file == null ? 'create_draft' : 'attach_media_draft',
        {
          'client_id': target.clientId,
          'audience': target.audience,
          if (target.file == null) ...{
            'kind': 'text',
            'body': target.text,
          } else
            'asset_id': target.assetId,
        },
      );
      if (!current(epoch, user)) return;
      target.storyId = data['id'] as String;
    }
    if (target.storyId != null) {
      await backend.call('delete_story', {'story_id': target.storyId});
    }
    if (!current(epoch, user)) return;
    if (target.assetId != null) {
      await backend.call('discard_media', {'asset_id': target.assetId});
    }
    if (!current(epoch, user)) return;
    if (profile) {
      avatar = MediaDraft()..kind = 'photo';
    } else {
      story = MediaDraft();
    }
    changed();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_epoch;
    super.dispose();
  }
}
