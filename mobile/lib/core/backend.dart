import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class MediaLocation {
  const MediaLocation(this.uri, this.headers);
  final Uri uri;
  final Map<String, String> headers;
}

class ApiFailure implements Exception {
  const ApiFailure(this.code, {this.retryAfter});
  final String code;
  final int? retryAfter;
  String get message => switch (code) {
    'RATE_LIMITED' => 'Please wait ${retryAfter ?? 60} seconds and retry.',
    'ACCOUNT_UNAVAILABLE' =>
      'Your account is unavailable. Open Help or sign out.',
    'AUTH_REQUIRED' => 'Please sign in again.',
    'APP_PAUSED' => 'Return to Nearby and retry sharing this draft.',
    'ONBOARDING_REQUIRED' =>
      'Complete your profile and agree to the guidelines.',
    'INVALID_INPUT' => 'Check the information and try again.',
    'PRESENCE_EXPIRED' => 'Refresh your location to join Nearby.',
    'COOLDOWN' => 'You can send another request after 24 hours.',
    'UNAVAILABLE' => 'This item is no longer available.',
    'MEDIA_NOT_READY' => 'Media is still processing. Please retry shortly.',
    'FILE_TOO_LARGE' => 'Choose a photo up to 8 MB or a video up to 25 MB.',
    'UNSUPPORTED_MEDIA' =>
      'Choose a JPG, PNG or WebP photo, or an MP4 or MOV video.',
    'PICKER_FAILED' =>
      'The gallery could not return your file. Please choose it again.',
    'INVALID_CREDENTIALS' => 'The email or password is incorrect.',
    'EMAIL_UNCONFIRMED' => 'Verify your email before signing in.',
    'AUTH_FAILED' =>
      'Could not complete sign-in. Check your details and connection.',
    _ => 'Unable to connect. Check your connection and retry.',
  };
  @override
  String toString() => code;
}

abstract class Backend {
  Future<MediaLocation> mediaLocation(
    String id, {
    bool thumbnail = false,
  }) async => throw const ApiFailure('MEDIA_UNAVAILABLE');
  Future<void> uploadMedia(
    String id,
    List<int> bytes,
    String mime,
    void Function(double) progress,
  ) async => throw const ApiFailure('MEDIA_UNAVAILABLE');
  String? get userId;
  String? get sessionIdentity => userId;
  Stream<void> get authChanges;
  bool get tokenRefreshOnly => false;
  bool get recovering;
  Future<Json> call(String operation, [Json payload = const {}]);
  Future<void> signIn(String email, String password);
  Future<void> register(String email, String password);
  Future<void> recover(String email);
  Future<void> verify(String email, String token, {bool recovery = false});
  Future<void> password(String password);
  Future<void> signOut();
  Future<void> subscribe(void Function() refresh);
  Future<void> unsubscribe();
}

class SupabaseBackend implements Backend {
  SupabaseBackend(this.client, {this.mediaUrl = ''});
  final SupabaseClient client;
  final String mediaUrl;
  @override
  Future<MediaLocation> mediaLocation(
    String id, {
    bool thumbnail = false,
  }) async {
    final session = client.auth.currentSession;
    if (session == null) throw const ApiFailure('AUTH_REQUIRED');
    final base = Uri.tryParse(mediaUrl);
    if (base == null ||
        base.host.isEmpty ||
        !['http', 'https'].contains(base.scheme)) {
      throw const ApiFailure('MEDIA_UNAVAILABLE');
    }
    return MediaLocation(
      base.replace(
        path: '${base.path.replaceFirst(RegExp(r'/$'), '')}/media/$id',
        queryParameters: {'variant': thumbnail ? 'thumb' : 'main'},
      ),
      {'Authorization': 'Bearer ${session.accessToken}'},
    );
  }

  @override
  Future<void> uploadMedia(
    String id,
    List<int> bytes,
    String mime,
    void Function(double) progress,
  ) async {
    final source = await mediaLocation(id);
    final request = http.StreamedRequest('PUT', source.uri)
      ..headers.addAll({...source.headers, 'Content-Type': mime})
      ..contentLength = bytes.length;
    final client = http.Client();
    try {
      final response = client.send(request);
      for (var offset = 0; offset < bytes.length; offset += 65536) {
        final end = (offset + 65536).clamp(0, bytes.length);
        request.sink.add(bytes.sublist(offset, end));
        progress(end / bytes.length);
        await Future<void>.delayed(Duration.zero);
      }
      await request.sink.close();
      final result = await response.timeout(const Duration(seconds: 90));
      await result.stream.drain<void>();
      if (result.statusCode != 200) {
        throw ApiFailure(
          result.statusCode == 422
              ? 'INVALID_INPUT'
              : result.statusCode == 429
              ? 'RATE_LIMITED'
              : 'MEDIA_UNAVAILABLE',
        );
      }
    } finally {
      client.close();
    }
  }

  bool _recovering = false;
  bool _tokenRefreshOnly = false;
  RealtimeChannel? _channel;
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  String? get sessionIdentity {
    try {
      final token = client.auth.currentSession?.accessToken;
      if (token == null) return null;
      return (jsonDecode(
            utf8.decode(
              base64Url.decode(base64Url.normalize(token.split('.')[1])),
            ),
          ) as Map)['session_id']
          as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  bool get recovering => _recovering;
  @override
  bool get tokenRefreshOnly => _tokenRefreshOnly;
  @override
  Stream<void> get authChanges => client.auth.onAuthStateChange.map((event) {
    _tokenRefreshOnly = event.event == AuthChangeEvent.tokenRefreshed;
    if (event.event == AuthChangeEvent.passwordRecovery) _recovering = true;
  });
  @override
  Future<Json> call(String operation, [Json payload = const {}]) async {
    try {
      final result = Map<String, dynamic>.from(
        await client
                .rpc(
                  'nearby',
                  params: {'operation': operation, 'payload': payload},
                )
                .timeout(const Duration(seconds: 15))
            as Map,
      );
      if (result['error'] != null) {
        throw ApiFailure(
          result['error'] as String,
          retryAfter: result['retry_after'] as int?,
        );
      }
      return result;
    } on ApiFailure {
      rethrow;
    } catch (_) {
      throw const ApiFailure('NETWORK');
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (e) {
      throw ApiFailure(
        e.code == 'email_not_confirmed'
            ? 'EMAIL_UNCONFIRMED'
            : 'INVALID_CREDENTIALS',
      );
    }
  }

  @override
  Future<void> register(String email, String password) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: 'com.nearby.pilot://auth',
    );
  }

  @override
  Future<void> recover(String email) async {
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'com.nearby.pilot://auth',
    );
  }

  @override
  Future<void> verify(
    String email,
    String token, {
    bool recovery = false,
  }) async {
    await client.auth.verifyOTP(
      email: email.trim(),
      token: token.trim(),
      type: recovery ? OtpType.recovery : OtpType.signup,
    );
    _recovering = recovery;
  }

  @override
  Future<void> password(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
    _recovering = false;
  }

  @override
  Future<void> signOut() async {
    _recovering = false;
    try {
      await client.auth.signOut();
    } finally {
      await client.auth.signOut(scope: SignOutScope.local);
    }
  }

  @override
  Future<void> subscribe(void Function() refresh) async {
    await unsubscribe();
    final id = userId;
    if (id == null) return;
    _channel = client
        .channel('inbox:$id', opts: const RealtimeChannelConfig(private: true))
        .onBroadcast(event: 'invalidate', callback: (_) => refresh())
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) refresh();
        });
  }

  @override
  Future<void> unsubscribe() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await client.removeChannel(channel);
  }
}
