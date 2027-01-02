import 'package:material_ui/material_ui.dart';

import '../app/controller.dart';
import 'backend.dart';
import 'design.dart';

class ApiPanel extends StatefulWidget {
  const ApiPanel({
    super.key,
    required this.c,
    required this.operation,
    this.args = const {},
    required this.builder,
    this.fill = false,
  });
  final AppController c;
  final String operation;
  final Json args;
  final Widget Function(Json) builder;
  final bool fill;
  @override
  State<ApiPanel> createState() => _ApiPanelState();
}

class _ApiPanelState extends State<ApiPanel> {
  late Future<Json> future;
  int revision = -1;
  List<Json> accumulated = [];
  Widget? retainedView;
  String? retainedUser, retainedSession;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    retainedUser = widget.c.backend.userId;
    retainedSession = widget.c.backend.sessionIdentity;
    revision = widget.c.revision;
    accumulated = [];
    future = widget.c.backend.call(widget.operation, widget.args);
  }

  @override
  void didUpdateWidget(covariant ApiPanel old) {
    super.didUpdateWidget(old);
    final requestChanged =
        old.operation != widget.operation ||
        old.args.toString() != widget.args.toString();
    final accountChanged =
        retainedUser != widget.c.backend.userId ||
        retainedSession != widget.c.backend.sessionIdentity;
    if (requestChanged || accountChanged) retainedView = null;
    if (revision != widget.c.revision || requestChanged || accountChanged) {
      load();
    }
  }

  Future<void> more(Json data) async {
    final pointer = data['next_cursor'] ?? data['before'];
    final old = [
      ...accumulated,
      ...(data['items'] as List? ?? []).map(
        (v) => Map<String, dynamic>.from(v as Map),
      ),
    ];
    setState(() {
      accumulated = old;
      future = widget.c.backend.call(widget.operation, {
        ...widget.args,
        if (data['before'] != null) 'before': pointer else 'cursor': pointer,
      });
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: future,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final content = buildContent(context, snapshot);
      final covered = loading && retainedView != null;
      return Stack(
        children: [
          ExcludeSemantics(
            excluding: covered,
            child: IgnorePointer(ignoring: covered, child: content),
          ),
          if (covered)
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Refreshing securely',
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget buildContent(BuildContext context, AsyncSnapshot<Json> snapshot) {
    if (retainedUser != widget.c.backend.userId ||
        retainedSession != widget.c.backend.sessionIdentity) {
      retainedView = null;
      return const SocialSkeleton();
    }
    if (snapshot.connectionState != ConnectionState.done) {
      // Keep editable elements mounted during a same-account refresh, while
      // an opaque layer hides stale content and excludes pointer/semantics.
      // This avoids closing the IME on Realtime updates. Errors and changes
      // of account/request dispose the old view rather than revealing it.
      return retainedView ?? const SocialSkeleton();
    }
    if (snapshot.hasError) {
      retainedView = null;
      return Column(
        children: [
          Text(
            snapshot.error is ApiFailure
                ? (snapshot.error as ApiFailure).message
                : 'Unable to load. Please retry.',
          ),
          TextButton(
            onPressed: () => setState(load),
            child: const Text('Retry'),
          ),
        ],
      );
    }
    final data = {...?snapshot.data};
    if (data['items'] is List && accumulated.isNotEmpty) {
      final combined = <String, Json>{};
      for (final item in [...accumulated, ...data['items'] as List]) {
        final row = Map<String, dynamic>.from(item as Map);
        combined[row['id'].toString()] = row;
      }
      final rows = combined.values.toList();
      if (rows.isNotEmpty && rows.first['ordinal'] != null) {
        rows.sort(
          (a, b) => (a['ordinal'] as int).compareTo(b['ordinal'] as int),
        );
      }
      data['items'] = rows;
    }
    retainedUser = widget.c.backend.userId;
    retainedSession = widget.c.backend.sessionIdentity;
    return retainedView = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.fill)
          Expanded(child: widget.builder(data))
        else
          widget.builder(data),
        if (snapshot.data?['next_cursor'] != null ||
            snapshot.data?['before'] != null)
          TextButton(
            onPressed: () => more(snapshot.data!),
            child: const Text('Load more'),
          ),
      ],
    );
  }
}
