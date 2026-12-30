import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../app/controller.dart';
import '../stories/protected_media.dart';

class AvatarEditor extends StatefulWidget {
  const AvatarEditor(this.c, {super.key});
  final AppController c;
  @override
  State<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends State<AvatarEditor> {
  XFile? selected;
  String requestId = const Uuid().v4();
  double? progress;
  Future<void> choose() => widget.c.run(() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    if (await file.length() > 8388608) throw const FormatException('Too large');
    if (mounted) {
      setState(() {
        selected = file;
        requestId = const Uuid().v4();
      });
    }
  });
  Future<void> save() => widget.c.run(() async {
    final file = selected;
    if (file == null) return;
    final mime = switch (file.name.toLowerCase().split('.').last) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw const FormatException('Unsupported photo'),
    };
    final bytes = await file.readAsBytes();
    final asset = await widget.c.backend.call('begin_media', {
      'client_id': requestId,
      'kind': 'photo',
      'mime': mime,
      'bytes': bytes.length,
      'purpose': 'avatar',
    });
    if (asset['state'] != 'ready') {
      await widget.c.backend.uploadMedia(asset['id'] as String, bytes, mime, (
        v,
      ) {
        if (mounted) setState(() => progress = v);
      });
    }
    await widget.c.backend.call('save_avatar', {'asset_id': asset['id']});
    if (mounted) {
      setState(() {
        selected = null;
        progress = null;
      });
    }
    await widget.c.refresh();
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Profile photo (optional). Shared only in an authorized profile context.',
      ),
      if (widget.c.me?['avatar_id'] != null)
        SizedBox(
          height: 96,
          child: ProtectedMedia(
            widget.c.backend,
            widget.c.me!['avatar_id'] as String,
            'photo',
            key: ValueKey(widget.c.me!['avatar_id']),
            thumbnail: true,
          ),
        ),
      if (progress != null)
        LinearProgressIndicator(
          value: progress == 1 ? null : progress,
          semanticsLabel: 'Processing private profile photo',
        ),
      OutlinedButton(
        onPressed: widget.c.busy ? null : choose,
        child: const Text('Choose profile photo'),
      ),
      if (selected != null)
        FilledButton(
          onPressed: widget.c.busy ? null : save,
          child: const Text('Process and save photo'),
        ),
      if (widget.c.me?['avatar_id'] != null)
        TextButton(
          onPressed: () => widget.c.mutate('save_avatar', {'asset_id': null}),
          child: const Text('Remove profile photo'),
        ),
    ],
  );
}
