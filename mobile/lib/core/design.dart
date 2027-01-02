import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import 'backend.dart';
import '../features/stories/protected_media.dart';

abstract final class NearbyDesign {
  static const accent = Color(0xFF6741D9), heart = Color(0xFFED4956);
  static const story = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFCAF45), Color(0xFFE1306C), Color(0xFF833AB4)],
  );
  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? Colors.black : Colors.white;
    final secondary = dark ? const Color(0xFF121212) : const Color(0xFFF7F7FA);
    final foreground = dark ? Colors.white : const Color(0xFF121212);
    final muted = dark ? const Color(0xFFA8A8A8) : const Color(0xFF65676B);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: dark ? const Color(0xFFB59AFF) : accent,
          onPrimary: dark ? Colors.black : Colors.white,
          surface: background,
          onSurface: foreground,
          onSurfaceVariant: muted,
          surfaceContainerHighest: secondary,
          outlineVariant: dark
              ? const Color(0xFF292929)
              : const Color(0xFFECECF1),
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
    );
    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: foreground, displayColor: foreground)
          .copyWith(
            headlineLarge: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.4,
              color: foreground,
            ),
            headlineSmall: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              letterSpacing: -.7,
              color: foreground,
            ),
            titleLarge: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
              color: foreground,
            ),
            titleMedium: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
            bodyMedium: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: foreground,
            ),
            bodySmall: TextStyle(fontSize: 12, height: 1.4, color: muted),
          ),
      iconTheme: IconThemeData(
        color: dark ? Colors.white : const Color(0xFF171717),
        size: 25,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: foreground,
          letterSpacing: -.6,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: secondary,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 46),
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: secondary,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 10,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 26,
            color: s.contains(WidgetState.selected)
                ? foreground
                : const Color(0xFF737373),
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: background,
        showDragHandle: true,
      ),
    );
  }
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: large ? 48 : 32,
        height: large ? 48 : 32,
        decoration: BoxDecoration(
          gradient: NearbyDesign.story,
          borderRadius: BorderRadius.circular(large ? 16 : 11),
        ),
        child: Icon(
          Icons.radar_rounded,
          color: Colors.white,
          size: large ? 32 : 23,
        ),
      ),
      const SizedBox(width: 9),
      Flexible(
        child: Text(
          'nearby',
          style: TextStyle(
            fontSize: large ? 34 : 27,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.3,
          ),
        ),
      ),
    ],
  );
}

class SocialAvatar extends StatelessWidget {
  const SocialAvatar({
    super.key,
    this.backend,
    this.assetId,
    this.name = '',
    this.size = 48,
    this.ring = false,
    this.viewed = false,
  });
  final Backend? backend;
  final String? assetId;
  final String name;
  final double size;
  final bool ring, viewed;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring ? 3 : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: ring && !viewed ? NearbyDesign.story : null,
        color: ring && viewed ? cs.outlineVariant : null,
      ),
      child: Container(
        padding: EdgeInsets.all(ring ? 3 : 0),
        decoration: BoxDecoration(shape: BoxShape.circle, color: cs.surface),
        child: ClipOval(
          child: ColoredBox(
            color: cs.surfaceContainerHighest,
            child: assetId != null && backend != null
                ? ProtectedMedia(
                    backend!,
                    assetId!,
                    'photo',
                    key: ValueKey(assetId),
                    thumbnail: true,
                    fit: BoxFit.cover,
                  )
                : Center(
                    child: Text(
                      name.trim().isEmpty
                          ? 'N'
                          : name.trim().characters.first.toUpperCase(),
                      style: TextStyle(
                        color: cs.primary,
                        fontSize: size * .32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
    this.icon,
    this.title,
    this.message, {
    super.key,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title, message;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
    child: Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 29),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class SocialSkeleton extends StatelessWidget {
  const SocialSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 12,
                        width: 120,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 9),
                      Container(
                        height: 9,
                        width: 175,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.c, {super.key});
  final AppController c;
  @override
  Widget build(BuildContext context) => c.notice == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.only(left: 16, top: 4, bottom: 4),
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    c.notice!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss notice',
                  onPressed: () {
                    c.notice = null;
                    c.changed();
                  },
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
        );
}

String relativeTime(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  if (date == null) return '';
  final d = DateTime.now().difference(date);
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes}m';
  if (d.inDays < 1) return '${d.inHours}h';
  return '${d.inDays}d';
}
