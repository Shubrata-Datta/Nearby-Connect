import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

class LocalPreview extends StatefulWidget {
  const LocalPreview(this.file, this.kind, {super.key});
  final XFile file;
  final String kind;
  @override
  State<LocalPreview> createState() => _LocalPreviewState();
}

class _LocalPreviewState extends State<LocalPreview> {
  VideoPlayerController? video;
  ImageProvider? image;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    if (widget.kind == 'video') {
      load();
    } else {
      image = ResizeImage(
        FileImage(File(widget.file.path)),
        width: 1080,
        allowUpscaling: false,
      );
    }
  }

  Future<void> load() async {
    try {
      final p = VideoPlayerController.file(File(widget.file.path));
      video = p;
      await p.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    video?.dispose();
    image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Container(
      height: 320,
      color: const Color(0xFF171717),
      alignment: Alignment.center,
      child: widget.kind == 'photo'
          ? Image(
              image: image!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text(
                'Photo selected',
                style: TextStyle(color: Colors.white),
              ),
            )
          : video?.value.isInitialized == true
          ? Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: video!.value.aspectRatio,
                  child: VideoPlayer(video!),
                ),
                IconButton.filledTonal(
                  tooltip: video!.value.isPlaying
                      ? 'Pause preview'
                      : 'Play preview',
                  onPressed: () async {
                    if (video!.value.isPlaying) {
                      await video!.pause();
                    } else {
                      await video!.play();
                    }
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    video!.value.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.movie_outlined, color: Colors.white, size: 42),
                const SizedBox(height: 8),
                Text(
                  failed ? 'Video selected' : 'Preparing preview',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
    ),
  );
}
