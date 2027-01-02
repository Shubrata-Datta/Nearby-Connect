import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nearby/app/controller.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/drafts.dart';
import 'package:nearby/core/location.dart';

import 'support/fakes.dart';

class GalleryFake implements GalleryPort {
  XFile? file;
  Completer<XFile?>? pending;
  int recoveries = 0;
  @override
  Future<XFile?> pick(String kind) async =>
      pending == null ? file : pending!.future;
  @override
  Future<XFile?> recover() async {
    recoveries++;
    return file;
  }
}

class MediaBackend extends TestBackend {
  final uploads = <String>[];
  final requests = <({String op, Json args})>[];
  Future<void> Function()? onUpload;
  bool ready = false, failLogout = false;
  @override
  Future<Json> call(String op, [Json args = const {}]) async {
    requests.add((op: op, args: {...args}));
    if (handler != null) return handler!(op, args);
    return switch (op) {
      'bootstrap' => profile,
      'begin_media' => {'id': 'asset', 'state': ready ? 'ready' : 'pending'},
      'create_draft' || 'attach_media_draft' => {'id': 'story'},
      'publish_story' => {'id': 'story'},
      _ => {'items': []},
    };
  }

  @override
  Future<void> uploadMedia(
    String id,
    List<int> bytes,
    String mime,
    void Function(double) progress,
  ) async {
    uploads.add(id);
    progress(.5);
    if (onUpload != null) await onUpload!();
    ready = true;
    progress(1);
  }

  @override
  Future<void> signOut() async {
    if (failLogout) throw const ApiFailure('NETWORK');
    await super.signOut();
  }
}

XFile fixture([String name = 'fixture.jpg']) =>
    XFile.fromData(Uint8List.fromList([1, 2, 3]), path: name);
void main() {
  test('P9 gallery background/resume preserves selected file, audience and Create without publishing', () async {
    final b = MediaBackend(), g = GalleryFake()..pending = Completer<XFile?>();
    final d = Drafts(b, gallery: g),
        l = TestLocation(),
        c = AppController(b, l, drafts: d);
    addTearDown(c.dispose);
    await c.start();
    c.selectTab(2);
    d.story.audience = 'nearby';
    final selection = d.pick('story', 'photo');
    await Future<void>.delayed(Duration.zero);
    await c.setForeground(false);
    expect(c.me, isNull);
    expect(c.stage, AppStage.background);
    g.pending!.complete(fixture());
    await selection;
    await c.setForeground(true);
    expect(c.stage, AppStage.ready);
    expect(c.tab, 2);
    expect(d.story.file, isNotNull);
    expect(d.story.audience, 'nearby');
    expect(b.requests.where((r) => r.op == 'publish_story'), isEmpty);
    expect(l.requests, 0);
  });
  test('P9 token refresh keeps the exact draft and idempotency keys', () async {
    final b = MediaBackend()..tokenRefreshOnly = true,
        g = GalleryFake()..file = fixture();
    final d = Drafts(b, gallery: g),
        c = AppController(b, TestLocation(), drafts: d);
    addTearDown(c.dispose);
    await c.start();
    await d.pick('story', 'photo');
    d.story.text = 'ব্যক্তিগত খসড়া';
    final original = d.story;
    b.events.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(identical(d.story, original), true);
    expect(d.story.file, isNotNull);
    expect(d.story.text, 'ব্যক্তিগত খসড়া');
    expect(c.stage, AppStage.ready);
  });
  for (final kind in ['photo', 'video']) {
    test(
      'P9 one Share action uploads $kind and prevents simultaneous duplicate posts',
      () async {
        final b = MediaBackend(),
            g = GalleryFake()
              ..file = fixture(kind == 'photo' ? 'fixture.jpg' : 'fixture.mp4'),
            d = Drafts(b, gallery: g);
        addTearDown(d.dispose);
        d.identify(b.id, b.sessionIdentity);
        await d.pick('story', kind);
        final hold = Completer<void>();
        b.onUpload = () => hold.future;
        final first = d.share();
        await Future<void>.delayed(Duration.zero);
        await d.share();
        hold.complete();
        await first;
        expect(b.uploads.length, 1);
        expect(b.requests.where((r) => r.op == 'publish_story').length, 1);
        expect(d.story.file, isNull);
        expect(d.story.audience, 'friends');
      },
    );
  }
  test(
    'P9 failed upload retries the same media request and retains audience/file',
    () async {
      final b = MediaBackend(),
          g = GalleryFake()..file = fixture('fixture.mp4'),
          d = Drafts(b, gallery: g);
      addTearDown(d.dispose);
      d.identify(b.id, b.sessionIdentity);
      await d.pick('story', 'video');
      d.story.audience = 'nearby';
      b.onUpload = () async {
        throw const ApiFailure('NETWORK');
      };
      await expectLater(d.share(), throwsA(isA<ApiFailure>()));
      expect(d.story.file, isNotNull);
      expect(d.story.audience, 'nearby');
      b.onUpload = null;
      await d.share();
      final attempts = b.requests.where((r) => r.op == 'begin_media').toList();
      expect(attempts.length, 2);
      expect(attempts[0].args['client_id'], attempts[1].args['client_id']);
      expect(b.requests.where((r) => r.op == 'publish_story').length, 1);
    },
  );
  test('P9 lost publish response retries the same Story instead of creating another', () async {
    final b = MediaBackend(), d = Drafts(b);
    addTearDown(d.dispose);
    d.identify(b.id, b.sessionIdentity);
    d.story.text = 'Synthetic text Story';
    var publishes = 0;
    b.handler = (op, a) async {
      if (op == 'create_draft') return {'id': 'fixed-story'};
      if (op == 'publish_story' && ++publishes == 1) {
        throw const ApiFailure('NETWORK');
      }
      return {};
    };
    await expectLater(d.share(), throwsA(isA<ApiFailure>()));
    expect(d.story.locked, true);
    await d.share();
    expect(b.requests.where((r) => r.op == 'create_draft').length, 1);
    expect(
      b.requests
          .where((r) => r.op == 'publish_story')
          .map((r) => r.args['story_id'])
          .toList(),
      ['fixed-story', 'fixed-story'],
    );
  });
  test('P9 permission loss during upload defers publication; retry reuses ready asset', () async {
    final b = MediaBackend(),
        g = GalleryFake()..file = fixture(),
        d = Drafts(b, gallery: g),
        l = TestLocation(),
        c = AppController(b, l, drafts: d);
    addTearDown(c.dispose);
    await c.start();
    await d.pick('story', 'photo');
    b.onUpload = () async {
      l.state = const LocationState(LocationAccess.denied, true);
      await c.recheck();
    };
    await expectLater(d.share(), throwsA(isA<ApiFailure>()));
    expect(b.requests.where((r) => r.op == 'publish_story'), isEmpty);
    expect(d.story.file, isNotNull);
    l.state = const LocationState(LocationAccess.granted, true);
    await c.recheck();
    b.onUpload = null;
    await d.share();
    expect(b.uploads.length, 1);
    expect(b.requests.where((r) => r.op == 'publish_story').length, 1);
  });
  test(
    'P9 failure before Story commit can discard without creating or publishing',
    () async {
      final b = MediaBackend(),
          g = GalleryFake()..file = fixture(),
          d = Drafts(b, gallery: g);
      addTearDown(d.dispose);
      d.identify(b.id, b.sessionIdentity);
      await d.pick('story', 'photo');
      b.handler = (op, a) async => throw const ApiFailure('RATE_LIMITED');
      await expectLater(d.share(), throwsA(isA<ApiFailure>()));
      await d.discard();
      expect(d.story.file, isNull);
      expect(
        b.requests.where(
          (r) => r.op == 'attach_media_draft' || r.op == 'publish_story',
        ),
        isEmpty,
      );
    },
  );
  test('P9 account switch during gallery cannot restore the previous private selection', () async {
    final b = MediaBackend(),
        g = GalleryFake()..pending = Completer<XFile?>(),
        s = MemoryPickerStore(),
        d = Drafts(b, gallery: g, store: s);
    addTearDown(d.dispose);
    d.identify('mina', 'mina');
    d.story.text = 'Old private draft';
    final future = d.pick('story', 'photo');
    await Future<void>.delayed(Duration.zero);
    b.id = 'rafi';
    d.identify('rafi', 'rafi');
    g.pending!.complete(fixture());
    await future;
    expect(d.story.file, isNull);
    expect(d.story.text, isEmpty);
    expect(await s.read(), isNull);
  });
  for (final accepted in [true, false]) {
    test(
      'P9 Android lost-data recovery requires matching account and session: $accepted',
      () async {
        final b = MediaBackend(),
            g = GalleryFake()..file = fixture(),
            s = MemoryPickerStore();
        await s.write({
          'owner': accepted ? 'mina' : 'other',
          'session': accepted ? 'mina' : 'other',
          'purpose': 'story',
          'kind': 'photo',
          'audience': 'nearby',
          'at': DateTime.now().toUtc().toIso8601String(),
        });
        final d = Drafts(b, gallery: g, store: s);
        addTearDown(d.dispose);
        d.identify('mina', 'mina');
        await d.recover();
        expect(d.story.file != null, accepted);
        expect(d.recoveredPurpose, accepted ? 'story' : null);
        expect(g.recoveries, 1);
        expect(await s.read(), isNull);
        expect(b.requests, isEmpty);
        if (accepted) expect(d.story.audience, 'nearby');
      },
    );
  }
  test(
    'P9 expired Android picker intent is drained without restoring media',
    () async {
      final b = MediaBackend(),
          g = GalleryFake()..file = fixture(),
          s = MemoryPickerStore();
      await s.write({
        'owner': 'mina',
        'session': 'mina',
        'purpose': 'story',
        'kind': 'photo',
        'at': DateTime.now()
            .subtract(const Duration(hours: 2))
            .toIso8601String(),
      });
      final d = Drafts(b, gallery: g, store: s);
      addTearDown(d.dispose);
      d.identify('mina', 'mina');
      await d.recover();
      expect(d.story.file, isNull);
      expect(await s.read(), isNull);
    },
  );
  test(
    'P9 cancelling gallery retains the existing draft and audience',
    () async {
      final b = MediaBackend(),
          g = GalleryFake()..file = fixture(),
          d = Drafts(b, gallery: g);
      addTearDown(d.dispose);
      d.identify('mina', 'mina');
      await d.pick('story', 'photo');
      final file = d.story.file;
      d.story.audience = 'nearby';
      g.file = null;
      await d.pick('story', 'photo');
      expect(d.story.file, same(file));
      expect(d.story.audience, 'nearby');
    },
  );
  test(
    'P9 avatar selection survives resume and only saves an avatar',
    () async {
      final b = MediaBackend(),
          g = GalleryFake()..pending = Completer<XFile?>(),
          d = Drafts(b, gallery: g),
          c = AppController(b, TestLocation(), drafts: d);
      addTearDown(c.dispose);
      await c.start();
      c.selectTab(4);
      c.openPage('edit');
      final selected = d.pick('avatar', 'photo');
      await Future<void>.delayed(Duration.zero);
      await c.setForeground(false);
      g.pending!.complete(fixture());
      await selected;
      await c.setForeground(true);
      expect(c.routes.last.page, 'edit');
      expect(d.avatar.file, isNotNull);
      await d.share(profile: true);
      expect(b.requests.where((r) => r.op == 'save_avatar').length, 1);
      expect(b.requests.where((r) => r.op == 'publish_story'), isEmpty);
    },
  );
  test('P9 offline logout clears drafts/navigation and blocks stale session resurrection', () async {
    final b = MediaBackend()..failLogout = true,
        c = AppController(b, TestLocation());
    addTearDown(c.dispose);
    await c.start();
    c.tab = 2;
    c.drafts.story.text = 'Private';
    c.messageDrafts['chat'] = {'text': 'Private'};
    c.openPage('settings');
    await c.signOut();
    expect(c.stage, AppStage.signedOut);
    expect(c.drafts.story.text, isEmpty);
    expect(c.routes, isEmpty);
    expect(c.messageDrafts, isEmpty);
    await c.recheck();
    expect(c.stage, AppStage.signedOut);
    expect(c.me, isNull);
  });
}
