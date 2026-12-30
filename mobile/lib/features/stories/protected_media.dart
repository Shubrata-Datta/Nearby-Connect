import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../../core/backend.dart';

class ProtectedMedia extends StatefulWidget {
  const ProtectedMedia(
    this.backend,
    this.assetId,
    this.kind, {
    super.key,
    this.thumbnail = false,
  });
  final Backend backend;
  final String assetId, kind;
  final bool thumbnail;
  @override
  State<ProtectedMedia> createState() => _ProtectedMediaState();
}

class _ProtectedMediaState extends State<ProtectedMedia> {
  VideoPlayerController? player;
  MemoryImage? image;
  String? error;
  final client = http.Client();
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final source = await widget.backend.mediaLocation(
        widget.assetId,
        thumbnail: widget.thumbnail,
      );
      if (widget.kind == 'video' && !widget.thumbnail) {
        final next = VideoPlayerController.networkUrl(
          source.uri,
          httpHeaders: source.headers,
        );
        player = next;
        await next.initialize();
        if (!mounted) {
          await next.dispose();
          return;
        }
        await next.play();
      } else {
        final request = http.Request('GET', source.uri)
          ..headers.addAll(source.headers);
        final response = await client.send(request);
        if (response.statusCode != 200) throw const ApiFailure('UNAVAILABLE');
        final builder = BytesBuilder();
        var bytes = 0;
        await for (final chunk in response.stream) {
          bytes += chunk.length;
          if (bytes > 8 * 1024 * 1024) throw const ApiFailure('UNAVAILABLE');
          builder.add(chunk);
        }
        if (!mounted) return;
        image = MemoryImage(builder.takeBytes());
      }
    } catch (_) {
      if (mounted) error = 'Media unavailable. Please reopen the Story.';
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    client.close();
    player?.dispose();
    image?.evict();
    image = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return Text(error!);
    if (image != null) {
      return Image(
        image: image!,
        gaplessPlayback: false,
        excludeFromSemantics: false,
        semanticLabel: 'Story photo',
      );
    }
    if (player?.value.isInitialized == true) {
      return AspectRatio(
        aspectRatio: player!.value.aspectRatio,
        child: VideoPlayer(player!),
      );
    }
    return const LinearProgressIndicator(
      semanticsLabel: 'Loading protected media',
    );
  }
}
