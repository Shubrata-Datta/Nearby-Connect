import 'dart:convert';

class AppConfig {
  const AppConfig(this.url, this.key, {this.mediaUrl = ''});
  const AppConfig.environment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      key = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
      mediaUrl = const String.fromEnvironment('MEDIA_URL');
  final String url;
  final String key;
  final String mediaUrl;
  bool get isValid {
    if (key.startsWith('eyJ')) {
      try {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(key.split('.')[1]))),
        ) as Map;
        if (payload['role'] != 'anon') return false;
      } catch (_) {
        return false;
      }
    }
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        key.isNotEmpty &&
        !key.contains('REPLACE_') &&
        !key.startsWith('sb_secret_');
  }
}
