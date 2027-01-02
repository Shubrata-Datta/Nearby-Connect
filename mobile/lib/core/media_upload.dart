import 'dart:async';

import 'package:http/http.dart' as http;

import 'backend.dart';

/// A single bounded PUT. Retries belong to the owned draft, which rechecks
/// identity, foreground access and the server's ready state before each attempt.
Future<void> putMedia(
  MediaLocation source,
  List<int> bytes,
  String mime,
  void Function(double) progress, {
  http.Client? transport,
  Duration timeout = const Duration(seconds: 90),
}) async {
  final client = transport ?? http.Client();
  final request = _MediaRequest(source.uri, bytes, progress)
    ..headers.addAll({...source.headers, 'Content-Type': mime});
  try {
    await (() async {
      final response = await client.send(request);
      await response.stream.drain<void>();
      if (response.statusCode == 200) return;
      throw ApiFailure(switch (response.statusCode) {
        401 => 'AUTH_REQUIRED',
        403 => 'UNAVAILABLE',
        413 => 'FILE_TOO_LARGE',
        422 => 'INVALID_INPUT',
        429 => 'RATE_LIMITED',
        502 || 503 || 504 => 'MEDIA_RETRYABLE',
        _ => 'MEDIA_UNAVAILABLE',
      });
    })().timeout(timeout);
  } on TimeoutException {
    throw const ApiFailure('MEDIA_RETRYABLE');
  } on http.ClientException {
    throw const ApiFailure('MEDIA_RETRYABLE');
  } finally {
    client.close();
  }
}

class _MediaRequest extends http.BaseRequest {
  _MediaRequest(Uri url, this.bytes, this.progress) : super('PUT', url) {
    contentLength = bytes.length;
    followRedirects = false;
  }
  final List<int> bytes;
  final void Function(double) progress;
  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_chunks());
  }

  Stream<List<int>> _chunks() async* {
    for (var offset = 0; offset < bytes.length; offset += 65536) {
      final end = (offset + 65536).clamp(0, bytes.length);
      yield bytes.sublist(offset, end);
      progress(end / bytes.length);
    }
  }
}
