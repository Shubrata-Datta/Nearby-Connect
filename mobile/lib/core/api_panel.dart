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
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    revision = widget.c.revision;
    accumulated = [];
    future = widget.c.backend.call(widget.operation, widget.args);
  }

  @override
  void didUpdateWidget(covariant ApiPanel old) {
    super.didUpdateWidget(old);
    if (revision != widget.c.revision ||
        old.operation != widget.operation ||
        old.args.toString() != widget.args.toString()) {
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
      if (snapshot.connectionState != ConnectionState.done) {
        return const SocialSkeleton();
      }
      if (snapshot.hasError) {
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
      return Column(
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
    },
  );
}
