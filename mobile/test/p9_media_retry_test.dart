import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/drafts.dart';
import 'package:nearby/core/media_upload.dart';

import 'p9_drafts_test.dart' as fixtures;

class UploadTransport extends http.BaseClient {
  UploadTransport(this.reply);
  final Future<http.StreamedResponse> Function() reply;
  bool closed = false;
  http.BaseRequest? request;
  List<int>? bytes;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    bytes = await request.finalize().toBytes();
    return reply();
  }

  @override
  void close() => closed = true;
}

void main() {
  final location = MediaLocation(
    Uri.parse('https://media.example.invalid/media/asset'),
    {'Authorization': 'Bearer test-only'},
  );
  for (final status in [200, 401, 403, 413, 422, 429, 500, 502, 503, 504]) {
    test(
      'Upload HTTP $status has a safe, explicit retry classification',
      () async {
        final transport = UploadTransport(
          () async => http.StreamedResponse(Stream.value([1]), status),
        );
        final progress = <double>[];
        final future = putMedia(
          location,
          List.filled(70000, 1),
          'image/jpeg',
          progress.add,
          transport: transport,
        );
        final expected = switch (status) {
          200 => null,
          401 => 'AUTH_REQUIRED',
          403 => 'UNAVAILABLE',
          413 => 'FILE_TOO_LARGE',
          422 => 'INVALID_INPUT',
          429 => 'RATE_LIMITED',
          502 || 503 || 504 => 'MEDIA_RETRYABLE',
          _ => 'MEDIA_UNAVAILABLE',
        };
        if (expected == null) {
          await future;
        } else {
          await expectLater(
            future,
            throwsA(isA<ApiFailure>().having((e) => e.code, 'code', expected)),
          );
        }
        expect(transport.closed, true);
        expect(transport.bytes!.length, 70000);
        expect(transport.request!.followRedirects, false);
        expect(transport.request!.headers['Authorization'], 'Bearer test-only');
        expect(progress.length, 2);
        expect(progress.last, 1);
      },
    );
  }
  for (final stage in ['headers', 'body', 'connection']) {
    test('Upload bounds $stage stalls and closes its connection', () async {
      final hold = Completer<http.StreamedResponse>(),
          body = StreamController<List<int>>();
      final transport = UploadTransport(() async {
        if (stage == 'connection') {
          throw http.ClientException('synthetic connection failure');
        }
        return stage == 'headers'
            ? hold.future
            : http.StreamedResponse(body.stream, 200);
      });
      await expectLater(
        putMedia(
          location,
          [1],
          'image/jpeg',
          (_) {},
          transport: transport,
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(
          isA<ApiFailure>().having((e) => e.code, 'code', 'MEDIA_RETRYABLE'),
        ),
      );
      expect(transport.closed, true);
      hold.complete(http.StreamedResponse(const Stream.empty(), 200));
      unawaited(body.close());
    });
  }
  test('Cold start retries twice, announces waiting, and shares exactly once with stable IDs', () async {
    final backend = fixtures.MediaBackend(),
        delays = <Duration>[],
        phases = <String>[];
    final drafts = Drafts(
      backend,
      gallery: fixtures.GalleryFake()..file = fixtures.fixture(),
      retryDelay: (d) async => delays.add(d),
    );
    addTearDown(drafts.dispose);
    drafts.identify(backend.id, backend.sessionIdentity);
    drafts.addListener(() => phases.add(drafts.story.phase));
    await drafts.pick('story', 'photo');
    drafts.story.audience = 'nearby';
    var attempts = 0;
    backend.onUpload = () async {
      if (++attempts < 3) throw const ApiFailure('MEDIA_RETRYABLE');
    };
    await drafts.share();
    expect(attempts, 3);
    expect(delays, [const Duration(seconds: 5), const Duration(seconds: 10)]);
    expect(backend.uploads.toSet(), {'asset'});
    expect(
      backend.requests
          .where((r) => r.op == 'begin_media')
          .map((r) => r.args['client_id'])
          .toSet()
          .length,
      1,
    );
    expect(backend.requests.where((r) => r.op == 'publish_story').length, 1);
    expect(
      backend.requests
          .firstWhere((r) => r.op == 'attach_media_draft')
          .args['audience'],
      'nearby',
    );
    expect(
      phases.any((s) => s.contains('waking up') && s.contains('2 of 3')),
      true,
    );
  });
  test('Three failed attempts stop automatically and retain a manually retryable draft', () async {
    final backend = fixtures.MediaBackend(), delays = <Duration>[];
    final drafts = Drafts(
      backend,
      gallery: fixtures.GalleryFake()..file = fixtures.fixture(),
      retryDelay: (d) async => delays.add(d),
    );
    addTearDown(drafts.dispose);
    drafts.identify(backend.id, backend.sessionIdentity);
    await drafts.pick('story', 'photo');
    final mediaId = drafts.story.mediaId;
    backend.onUpload = () async => throw const ApiFailure('MEDIA_RETRYABLE');
    await expectLater(drafts.share(), throwsA(isA<ApiFailure>()));
    expect(backend.uploads.length, 3);
    expect(delays.length, 2);
    expect(drafts.story.file, isNotNull);
    expect(drafts.story.mediaId, mediaId);
    expect(drafts.story.working, false);
    expect(drafts.story.error, contains('Your draft is kept'));
    expect(backend.requests.where((r) => r.op == 'publish_story'), isEmpty);
  });
  for (final action in ['background', 'account switch', 'ready response']) {
    test(
      'Cold start retry rechecks $action before any further upload or publication',
      () async {
        final backend = fixtures.MediaBackend();
        late Drafts drafts;
        var foreground = true;
        drafts = Drafts(
          backend,
          gallery: fixtures.GalleryFake()..file = fixtures.fixture(),
          retryDelay: (_) async {
            if (action == 'background') foreground = false;
            if (action == 'account switch') {
              backend.id = 'other';
              drafts.identify('other', 'other');
            }
            if (action == 'ready response') backend.ready = true;
          },
        );
        addTearDown(drafts.dispose);
        drafts.allowed = () => foreground;
        drafts.identify(backend.id, backend.sessionIdentity);
        await drafts.pick('story', 'photo');
        backend.onUpload = () async =>
            throw const ApiFailure('MEDIA_RETRYABLE');
        if (action == 'ready response') {
          await drafts.share();
        } else {
          await expectLater(drafts.share(), throwsA(isA<ApiFailure>()));
        }
        expect(backend.uploads.length, 1);
        expect(
          backend.requests.where((r) => r.op == 'publish_story').length,
          action == 'ready response' ? 1 : 0,
        );
        if (action == 'account switch') expect(drafts.story.file, isNull);
      },
    );
  }
  for (final code in [
    'AUTH_REQUIRED',
    'UNAVAILABLE',
    'INVALID_INPUT',
    'RATE_LIMITED',
  ]) {
    test('Upload $code is never automatically retried', () async {
      final backend = fixtures.MediaBackend();
      final drafts = Drafts(
        backend,
        gallery: fixtures.GalleryFake()..file = fixtures.fixture(),
        retryDelay: (_) async => fail('Unexpected retry'),
      );
      addTearDown(drafts.dispose);
      drafts.identify(backend.id, backend.sessionIdentity);
      await drafts.pick('story', 'photo');
      backend.onUpload = () async => throw ApiFailure(code);
      await expectLater(drafts.share(), throwsA(isA<ApiFailure>()));
      expect(backend.uploads.length, 1);
    });
  }
}
