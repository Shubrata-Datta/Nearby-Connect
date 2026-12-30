import 'package:flutter_test/flutter_test.dart';
import 'package:nearby/core/backend.dart';
import 'package:nearby/core/config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const url = 'https://egipltbwzuxlfkbajwlj.supabase.co';
  const key = 'sb_publishable_synthetic';
  const media = '$url/functions/v1/nearby-media';
  test(
    'P8 staging fails closed on local, other-project and media endpoints',
    () {
      expect(
        const AppConfig(
          url,
          key,
          environment: 'staging',
          mediaUrl: media,
        ).isValid,
        isTrue,
      );
      for (final value in [
        'http://10.0.2.2:54321',
        'http://127.0.0.1:54321',
        'https://other.supabase.co',
      ]) {
        expect(
          AppConfig(
            value,
            key,
            environment: 'staging',
            mediaUrl: media,
          ).isValid,
          isFalse,
        );
      }
      expect(
        const AppConfig(
          url,
          key,
          environment: 'staging',
          mediaUrl: 'http://localhost:54328',
        ).isValid,
        isFalse,
      );
      expect(
        const AppConfig(
          url,
          'sb_secret_synthetic',
          environment: 'staging',
          mediaUrl: media,
        ).isValid,
        isFalse,
      );
    },
  );
  test('P8 media URLs preserve hosted function prefix and private session header', () async {
    final client = SupabaseClient(url, key);
    addTearDown(client.dispose);
    // No privileged credentials or network: recover a synthetic local session.
    await client.auth.recoverSession(
      '''{"access_token":"synthetic-access","refresh_token":"synthetic-refresh","token_type":"bearer","expires_in":3600,"expires_at":4102444800,"user":{"id":"00000000-0000-0000-0000-000000000001","aud":"authenticated","app_metadata":{},"user_metadata":{},"created_at":"2026-12-30T00:00:00Z"}}''',
    );
    const id = '00000000-0000-0000-0000-000000000002';
    final backend = SupabaseBackend(client, mediaUrl: media);
    final source = await backend.mediaLocation(id, thumbnail: true);
    expect(source.uri.toString(), '$media/media/$id?variant=thumb');
    expect(source.headers['Authorization'], 'Bearer synthetic-access');
    expect(source.uri.queryParameters.containsKey('token'), isFalse);
  });
}
