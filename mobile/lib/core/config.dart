import 'dart:convert';

class AppConfig {
  const AppConfig(
    this.url,
    this.key, {
    this.mediaUrl = '',
    this.environment = 'local',
  });
  const AppConfig.environment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      key = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      mediaUrl = const String.fromEnvironment('MEDIA_URL'),
      environment = const String.fromEnvironment(
        'NEARBY_ENV',
        defaultValue: 'local',
      );
  final String url;
  final String key;
  final String mediaUrl;
  final String environment;
  bool get isValid {
    if (key.startsWith('eyJ')) {
      try {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(key.split('.')[1]))),
        ) as Map;
        if (payload['role'] != 'anon' ||
            (environment == 'staging' &&
                payload['ref'] != 'egipltbwzuxlfkbajwlj')) {
          return false;
        }
      } catch (_) {
        return false;
      }
    }
    final uri = Uri.tryParse(url);
    if (!['local', 'staging'].contains(environment)) return false;
    if (environment == 'staging' &&
        (url != 'https://egipltbwzuxlfkbajwlj.supabase.co' ||
            mediaUrl != '$url/functions/v1/nearby-media' ||
            !(key.startsWith('sb_publishable_') || key.startsWith('eyJ')))) {
      return false;
    }
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        key.isNotEmpty &&
        !key.contains('REPLACE_') &&
        !key.startsWith('sb_secret_');
  }
}
