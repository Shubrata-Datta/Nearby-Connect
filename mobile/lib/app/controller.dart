import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/backend.dart';
import '../core/location.dart';
import '../core/pending_presence.dart';
import '../core/drafts.dart';

import 'package:uuid/uuid.dart';

enum AppStage {
  checking,
  location,
  signedOut,
  onboarding,
  ready,
  unavailable,
  background,
}

class AppController extends ChangeNotifier {
  AppController(
    this.backend,
    this.location, {
    DateTime Function()? now,
    PendingPresence? pending,
    Drafts? drafts,
  }) : now = now ?? DateTime.now,
       drafts = drafts ?? Drafts(backend),
       pending = pending ?? MemoryPendingPresence() {
    this.drafts.allowed = () =>
        foreground &&
        stage == AppStage.ready &&
        locationState.permitsEntry &&
        !_locallySignedOut;
  }
  final Drafts drafts;
  int tab = 0;
  final List<({String page, String? id})> routes = [];
  final Map<String, Json> messageDrafts = {};
  final Set<String> viewedStories = {};
  List<String> storyPlaylist = [];
  bool inboxRequests = false;
  bool _locallySignedOut = false;
  void selectTab(int value) {
    tab = value;
    routes.clear();
    changed();
  }

  void openPage(String page, [String? id]) {
    routes.add((page: page, id: id));
    changed();
  }

  void back() {
    if (routes.isNotEmpty) {
      routes.removeLast();
    } else {
      tab = 0;
    }
    changed();
  }

  void clearAccountUi() {
    tab = 0;
    routes.clear();
    messageDrafts.clear();
    viewedStories.clear();
    storyPlaylist = [];
    inboxRequests = false;
  }

  Future<void> signIn(String email, String password) async {
    await backend.signIn(email, password);
    _locallySignedOut = false;
    await recheck();
  }

  final PendingPresence pending;
  final Backend backend;
  final LocationPort location;
  final DateTime Function() now;
  AppStage stage = AppStage.checking;
  LocationState locationState = const LocationState(
    LocationAccess.unknown,
    false,
  );
  LocationFix? fix;
  Json? me;
  String? notice;
  bool busy = false;
  bool foreground = true;
  // A visible Android window can briefly lose focus to system/IME UI without
  // being hidden. Suspend access immediately, but keep its form elements alive
  // until focus returns and the normal permission/account checks finish.
  bool retainPresentation = false;
  int presentationEpoch = 0;
  bool _disposed = false;
  int generation = 0;
  int revision = 0;
  int authorizationRevision = 0;
  StreamSubscription<void>? _auth;
  StreamSubscription<void>? _settings;
  Timer? _ticker;
  bool _ticking = false;
  String? _account, visibilityId;
  DateTime? visibleUntil, freshUntil, _lastFix;
  Duration serverOffset = Duration.zero;
  int sequence = 0;
  bool removalPending = false;
  List<Json> nearbyCards = [];
  String discoveryState = 'hidden';
  DateTime get serverNow => now().add(serverOffset);
  bool get visible =>
      visibilityId != null &&
      visibleUntil != null &&
      serverNow.isBefore(visibleUntil!);
  int get visibleMinutes =>
      visible ? (visibleUntil!.difference(serverNow).inSeconds / 60).ceil() : 0;

  Future<void> start() async {
    _settings = location.changes.listen(
      (_) {
        if (foreground) unawaited(recheck());
      },
      onError: (_) {
        /* Resume and manual retry still recheck OS state. */
      },
    );
    _auth = backend.authChanges.listen((_) {
      // A rotated token for the current ready account revalidates data without
      // destroying active forms. Other auth transitions still take the full gate.
      if (backend.tokenRefreshOnly &&
          backend.userId == _account &&
          stage == AppStage.ready &&
          foreground &&
          !backend.recovering) {
        unawaited(refresh());
      } else {
        unawaited(recheck());
      }
    });
    await recheck();
  }

  void changed() {
    if (!_disposed) notifyListeners();
  }

  void clearPrivate() {
    me = null;
    fix = null;
    nearbyCards = [];
    freshUntil = null;
  }

  Future<void> recheck() async {
    final epoch = ++generation;
    retainPresentation =
        retainPresentation ||
        (foreground &&
            (stage == AppStage.signedOut ||
                stage == AppStage.onboarding ||
                stage == AppStage.ready));
    final user = backend.userId;
    if (_account != user) clearAccountUi();
    drafts.identify(user, backend.sessionIdentity);
    stage = foreground ? AppStage.checking : AppStage.background;
    clearPrivate();
    changed();
    await location.stop();
    await backend.unsubscribe();
    _ticker?.cancel();
    try {
      final state = await location.inspect();
      if (epoch != generation || !foreground) return;
      locationState = state;
      if (!state.permitsEntry) {
        stage = AppStage.location;
        changed();
        await stopPresence(cancel: false);
        return;
      }
      if (backend.userId == null || _locallySignedOut) {
        stage = AppStage.signedOut;
        changed();
        return;
      }
      if (_account != backend.userId) {
        visibilityId = null;
        visibleUntil = null;
        sequence = 0;
        _account = backend.userId;
      }
      await flushPresence();
      final data = await backend.call('bootstrap');
      if (epoch != generation || !foreground) return;
      me = data;
      if (data['onboarded'] == true) {
        await drafts.recover();
        if (epoch != generation || !foreground) return;
        if (drafts.recoveredPurpose != null) {
          if (drafts.recoveredPurpose == 'avatar') {
            tab = 4;
            routes.add((page: 'edit', id: null));
          } else {
            tab = 2;
          }
          drafts.recoveredPurpose = null;
        }
      }
      stage = data['onboarded'] == true ? AppStage.ready : AppStage.onboarding;
      notice = null;
      changed();
      if (stage == AppStage.ready) {
        await syncVisibility();
        if (epoch != generation || !foreground) return;
        await backend.subscribe(() => unawaited(refresh()));
        if (epoch != generation || !foreground) return;
        await refreshFix();
        if (epoch != generation || !foreground) return;
        await refreshDiscovery();
        if (epoch != generation || !foreground) return;
        _ticker = Timer.periodic(
          const Duration(seconds: 1),
          (_) => unawaited(tick()),
        );
      }
    } catch (e) {
      if (epoch != generation || !foreground) return;
      stage = AppStage.unavailable;
      notice = e is ApiFailure ? e.message : 'Unable to connect. Please retry.';
      changed();
    } finally {
      if (epoch == generation && foreground) {
        retainPresentation = false;
        changed();
      }
    }
  }

  Future<void> refresh() async {
    if (stage != AppStage.ready || !foreground) return;
    authorizationRevision++;
    revision++;
    nearbyCards = [];
    changed();
    final epoch = generation;
    try {
      final data = await backend.call('bootstrap');
      if (epoch != generation) return;
      me = data;
      await refreshDiscovery();
      changed();
    } on ApiFailure catch (e) {
      if (epoch != generation) return;
      if (e.code == 'ACCOUNT_UNAVAILABLE' || e.code == 'AUTH_REQUIRED') {
        clearPrivate();
        stage = AppStage.unavailable;
      }
      notice = e.message;
      changed();
    }
  }

  Future<void> refreshFix() async {
    if (!foreground || !locationState.permitsEntry) return;
    final epoch = generation;
    _lastFix = now();
    try {
      final reading = await location.current();
      if (epoch != generation || !foreground) return;
      fix = reading.usableAt(now()) ? reading : null;
      if (fix == null) {
        notice =
            'Location is too old or approximate. Retry outdoors for Nearby.';
      }
    } catch (_) {
      if (epoch != generation) return;
      fix = null;
      notice = 'No accurate location yet. Retry for Nearby.';
    }
    if (fix != null && visible) {
      try {
        await uploadPresence();
      } on ApiFailure catch (error) {
        nearbyCards = [];
        discoveryState = error.code == 'NETWORK' ? 'offline' : 'failure';
        notice = error.message;
        changed();
        rethrow;
      }
    }
    changed();
  }

  Future<void> requestLocation() => run(() async {
    await location.request();
    await recheck();
  });
  Future<void> setForeground(bool value, {bool transient = false}) async {
    if (foreground == value) {
      if (!value && retainPresentation && !transient) {
        retainPresentation = false;
        presentationEpoch++;
        changed();
      }
      return;
    }
    if (!value) {
      retainPresentation = transient;
      if (!transient) presentationEpoch++;
    }
    foreground = value;
    if (!value) {
      _ticker?.cancel();
      ++generation;
      stage = AppStage.background;
      clearPrivate();
      changed();
      await location.stop();
      await backend.unsubscribe();
      await stopPresence(cancel: false);
    } else {
      await recheck();
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy ||
        !foreground ||
        stage == AppStage.background ||
        stage == AppStage.checking) {
      return;
    }
    busy = true;
    notice = null;
    changed();
    try {
      await action();
    } on ApiFailure catch (e) {
      notice = e.message;
    } catch (_) {
      notice = 'Unable to complete this action. Check your information and connection, then retry.';
    } finally {
      busy = false;
      changed();
    }
  }

  Future<void> saveProfile(Json profile) => run(() async {
    await backend.call('save_profile', profile);
    await recheck();
  });
  Future<void> signOut() async {
    if (busy) return;
    busy = true;
    _locallySignedOut = true;
    ++generation;
    authorizationRevision++;
    stage = AppStage.checking;
    clearPrivate();
    clearAccountUi();
    var failed = false;
    try {
      await drafts.clear();
    } catch (_) {
      failed = true;
    }
    changed();
    try {
      await location.stop();
    } catch (_) {
      failed = true;
    }
    try {
      await stopPresence(cancel: true);
    } catch (_) {
      failed = true;
    }
    ++generation;
    visibilityId = null;
    visibleUntil = null;
    _ticker?.cancel();
    clearPrivate();
    stage = AppStage.signedOut;
    changed();
    try {
      await backend.unsubscribe();
    } catch (_) {
      failed = true;
    }
    try {
      await backend.signOut();
    } catch (_) {
      failed = true;
    }
    busy = false;
    notice = failed || removalPending
        ? 'Logged out on this device. Some online cleanup is pending; nearby visibility expires shortly.'
        : null;
    stage = locationState.permitsEntry ? AppStage.signedOut : AppStage.location;
    changed();
  }

  Future<void> deleteAccount() => run(() async {
    authorizationRevision++;
    changed();
    final receipt = await backend.call('request_account_deletion', {
      'confirm': 'DELETE',
    });
    ++generation;
    clearAccountUi();
    await drafts.clear();
    _ticker?.cancel();
    clearPrivate();
    visibilityId = null;
    visibleUntil = null;
    stage = AppStage.signedOut;
    changed();
    await backend.unsubscribe();
    await location.stop();
    await backend.signOut();
    notice =
        'Account hidden and deletion queued. Receipt: ${receipt['receipt']}';
  });

  @override
  void dispose() {
    _disposed = true;
    ++generation;
    _ticker?.cancel();
    unawaited(_auth?.cancel());
    unawaited(_settings?.cancel());
    unawaited(location.stop());
    unawaited(backend.unsubscribe());
    drafts.dispose();
    super.dispose();
  }

  Future<void> syncVisibility() async {
    final epoch = generation;
    final state = await backend.call('visibility_state');
    if (epoch != generation || !foreground) return;
    visibilityId = state['session_id'] as String?;
    visibleUntil = DateTime.tryParse(state['until_at'] as String? ?? '');
    sequence = (state['sequence'] as int?) ?? 0;
    if (state['server_now'] != null) {
      serverOffset = DateTime.parse(state['server_now'] as String)
          .difference(now());
    }
  }

  Future<void> flushPresence() async {
    final user = backend.userId;
    if (user == null) return;
    final saved = await pending.read(user);
    if (user != backend.userId) return;
    if (saved == null) {
      removalPending = false;
      return;
    }
    try {
      await backend.call(
        saved['operation'] as String,
        Map<String, dynamic>.from(saved['payload'] as Map),
      );
    } on ApiFailure catch (e) {
      if (e.code != 'PRESENCE_EXPIRED') {
        removalPending = true;
        rethrow;
      }
    }
    if (user != backend.userId) return;
    await pending.write(user, null);
    removalPending = false;
  }

  Future<void> startVisibility(int minutes) => run(() async {
    if (stage != AppStage.ready || !foreground) return;
    final epoch = generation;
    await flushPresence();
    if (epoch != generation || !foreground) return;
    final result = await backend.call('start_visibility', {
      'minutes': minutes,
      'request_id': const Uuid().v4(),
    });
    if (epoch != generation || !foreground) return;
    visibilityId = result['session_id'] as String?;
    visibleUntil = DateTime.tryParse(result['until_at'] as String? ?? '');
    sequence = (result['sequence'] as int?) ?? 0;
    if (result['server_now'] != null) {
      serverOffset = DateTime.parse(result['server_now'] as String)
          .difference(now());
    }
    await refreshFix();
    await refreshDiscovery();
  });
  Future<void> uploadPresence() async {
    final reading = fix;
    if (!foreground ||
        !visible ||
        reading == null ||
        !reading.usableAt(now()) ||
        stage != AppStage.ready) {
      return;
    }
    await flushPresence();
    if (!foreground || !visible || stage != AppStage.ready) return;
    final epoch = generation;
    final result = await backend.call('update_presence', {
      'session_id': visibilityId,
      'sequence': ++sequence,
      'latitude': reading.latitude,
      'longitude': reading.longitude,
      'accuracy': reading.accuracy,
      'fix_at': reading.time.toUtc().toIso8601String(),
    });
    if (epoch != generation) return;
    freshUntil = DateTime.tryParse(result['fresh_until'] as String? ?? '');
  }

  Future<void> stopPresence({required bool cancel}) async {
    final id = visibilityId, user = backend.userId;
    nearbyCards = [];
    freshUntil = null;
    if (cancel) {
      visibilityId = null;
      visibleUntil = null;
    }
    changed();
    if (id == null || user == null) return;
    final action = {
      'operation': cancel ? 'end_visibility' : 'pause_presence',
      'payload': {'session_id': id, 'sequence': ++sequence},
    };
    try {
      final previous = await pending.read(user);
      if (previous?['operation'] == 'end_visibility') {
        await flushPresence();
        return;
      }
      await pending.write(user, action);
      removalPending = true;
      await flushPresence();
    } catch (_) {
      removalPending = true;
      notice = 'Removal is pending while offline. Discovery expires within 90 seconds.';
    }
    changed();
  }

  Future<void> refreshDiscovery({String? cursor}) async {
    if (stage != AppStage.ready || !foreground) return;
    if (!visible) {
      nearbyCards = [];
      discoveryState = 'hidden';
      changed();
      return;
    }
    if (fix == null || freshUntil == null || !serverNow.isBefore(freshUntil!)) {
      nearbyCards = [];
      discoveryState = 'accuracy';
      changed();
      return;
    }
    final epoch = generation;
    try {
      final result = await backend.call('list_nearby', {'cursor': ?cursor});
      if (epoch != generation) return;
      final cards = (result['items'] as List? ?? [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      nearbyCards = cursor == null ? cards : [...nearbyCards, ...cards];
      nearbyCursor = result['next_cursor'] as String?;
      discoveryState = nearbyCards.isEmpty ? 'empty' : 'ready';
    } on ApiFailure catch (e) {
      if (epoch != generation) return;
      nearbyCards = [];
      discoveryState = e.code == 'NETWORK' ? 'offline' : 'failure';
      notice = e.message;
    }
    changed();
  }

  String? nearbyCursor;
  Future<void> mutate(String op, [Json args = const {}]) => run(() async {
    authorizationRevision++;
    changed();
    await backend.call(op, args);
    await refresh();
  });
  Future<void> tick() async {
    if (_ticking || !foreground || stage != AppStage.ready) return;
    _ticking = true;
    try {
      final state = await location.inspect();
      if (!state.permitsEntry) {
        ++generation;
        locationState = state;
        stage = AppStage.location;
        clearPrivate();
        changed();
        await stopPresence(cancel: false);
        await recheck();
        return;
      }
      if (visibilityId != null && !visible) {
        await stopPresence(cancel: true);
      }
      if (freshUntil != null && !serverNow.isBefore(freshUntil!)) {
        nearbyCards = [];
        discoveryState = 'accuracy';
      }
      if (visible &&
          (_lastFix == null || now().difference(_lastFix!).inSeconds >= 30)) {
        await refreshFix();
        await refreshDiscovery();
      }
    } catch (_) {
      nearbyCards = [];
      discoveryState = 'offline';
    } finally {
      _ticking = false;
      changed();
    }
  }
}
