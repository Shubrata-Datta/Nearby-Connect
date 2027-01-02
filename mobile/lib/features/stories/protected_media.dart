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
    this.fit = BoxFit.contain,
    this.paused = false,
  });
  final Backend backend;
  final String assetId, kind;
  final bool thumbnail;
  final BoxFit fit;
  final bool paused;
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
        if (!widget.paused) await next.play();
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
  void didUpdateWidget(covariant ProtectedMedia old) {
    super.didUpdateWidget(old);
    if (old.paused != widget.paused) {
      if (widget.paused) {
        player?.pause();
      } else {
        player?.play();
      }
    }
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
        fit: widget.fit,
      );
    }
    if (player?.value.isInitialized == true) {
      return AspectRatio(
        aspectRatio: player!.value.aspectRatio,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            VideoPlayer(player!),
            VideoProgressIndicator(
              player!,
              allowScrubbing: true,
              padding: const EdgeInsets.all(8),
            ),
            Positioned(
              right: 8,
              bottom: 12,
              child: IconButton.filledTonal(
                tooltip: player!.value.isPlaying ? 'Pause video' : 'Play video',
                onPressed: () async {
                  if (player!.value.isPlaying) {
                    await player!.pause();
                  } else {
                    await player!.play();
                  }
                  if (mounted) setState(() {});
                },
                icon: Icon(
                  player!.value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return const LinearProgressIndicator(
      semanticsLabel: 'Loading protected media',
    );
  }
}
