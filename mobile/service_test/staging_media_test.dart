import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/drafts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FixtureGallery implements GalleryPort {
  XFile? file;
  @override
  Future<XFile?> pick(String kind) async => file;
  @override
  Future<XFile?> recover() async => null;
}

void main() {
  test('P9 production draft and HTTP uploader process hosted photo/video securely', () async {
    const url = String.fromEnvironment('SUPABASE_URL');
    if (!const bool.fromEnvironment('STAGING_SERVICE_TEST') ||
        url != 'https://egipltbwzuxlfkbajwlj.supabase.co') {
      throw StateError('Explicit verified staging test settings required');
    }
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    final clients = [SupabaseClient(url, key), SupabaseClient(url, key)];
    final owner = SupabaseBackend(
      clients[0],
      mediaUrl: '$url/functions/v1/nearby-media',
    );
    final gallery = FixtureGallery();
    // Use the real draft pipeline and a file-only gallery adapter. No network,
    // validation, authentication or HTTP transport is mocked in this test.
    final mediaDrafts = Drafts(owner, gallery: gallery);
    try {
      await owner.signIn(
        const String.fromEnvironment('TEST_EMAIL_1'),
        const String.fromEnvironment('TEST_PASSWORD_1'),
      );
      await clients[1].auth.signInWithPassword(
        email: const String.fromEnvironment('TEST_EMAIL_2'),
        password: const String.fromEnvironment('TEST_PASSWORD_2'),
      );
      mediaDrafts.identify(owner.userId, owner.sessionIdentity);
      for (final kind in ['photo', 'video']) {
        gallery.file = XFile(
          kind == 'photo'
              ? const String.fromEnvironment('TEST_PHOTO')
              : const String.fromEnvironment('TEST_VIDEO'),
        );
        await mediaDrafts.pick('story', kind);
        final target = mediaDrafts.story;
        expect(target.file, isNotNull);
        expect(target.audience, 'friends');
        await mediaDrafts.share();
        expect(target.error, isNull);
        expect(target.ready, true);
        expect(target.storyId, isNotNull);
        expect(mediaDrafts.story.file, isNull);
        final source = await owner.mediaLocation(target.assetId!);
        final download = await http
            .get(source.uri, headers: source.headers)
            .timeout(const Duration(seconds: 30));
        expect(download.statusCode, 200);
        if (kind == 'photo') {
          expect(download.bodyBytes.take(3), [255, 216, 255]);
        } else {
          expect(
            String.fromCharCodes(download.bodyBytes.sublist(4, 8)),
            'ftyp',
          );
        }
        expect((await http.get(source.uri)).statusCode, 401);
        expect(
          (await http.get(
            source.uri,
            headers: {
              'Authorization':
                  'Bearer ${clients[1].auth.currentSession!.accessToken}',
            },
          )).statusCode,
          403,
        );
        final range = await http.get(
          source.uri,
          headers: {...source.headers, 'Range': 'bytes=0-31'},
        );
        expect(range.statusCode, 206);
        expect(range.bodyBytes.length, 32);
        // An upload whose response was lost can be resent with the same asset.
        await owner.uploadMedia(
          target.assetId!,
          await gallery.file!.readAsBytes(),
          Drafts.mimeFor(gallery.file!),
          (_) {},
        );
      }
      final stories =
          (await owner.call('list_stories', {'audience': 'own'}))['items']
              as List;
      expect(stories.length, 2);
      expect(stories.map((s) => s['kind']).toSet(), {'photo', 'video'});
    } finally {
      mediaDrafts.dispose();
      for (final client in clients) {
        await client.dispose();
      }
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}
