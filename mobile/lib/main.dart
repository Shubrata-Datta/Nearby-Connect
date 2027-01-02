import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/controller.dart';
import 'core/backend.dart';
import 'core/location.dart';
import 'core/pending_presence.dart';

import 'core/config.dart';
import 'core/drafts.dart';
import 'core/design.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const config = AppConfig.environment();
  if (!config.isValid) {
    runApp(const NearbyBootstrap());
    return;
  }
  try {
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.key,
      debug: false,
    );
    final backend = SupabaseBackend(
      Supabase.instance.client,
      mediaUrl: config.mediaUrl,
    );
    runApp(
      NearbyApp(
        AppController(
          backend,
          DeviceLocation(),
          pending: DevicePendingPresence(),
          drafts: Drafts(backend, store: DevicePickerStore()),
        ),
      ),
    );
  } catch (_) {
    runApp(const NearbyBootstrap());
  }
}

class NearbyBootstrap extends StatelessWidget {
  const NearbyBootstrap({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Nearby',
    theme: NearbyDesign.theme(Brightness.light),
    home: const SetupMessage(),
  );
}

class SetupMessage extends StatelessWidget {
  const SetupMessage({super.key, this.config = const AppConfig.environment()});
  final AppConfig config;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nearby')),
    body: const SafeArea(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Local setup needed. Copy local.example.json to local.json, '
          'enter your local Supabase URL and publishable key, then restart Nearby. '
          'Never put a server secret in the app.',
        ),
      ),
    ),
  );
}
