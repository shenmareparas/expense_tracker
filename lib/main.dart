import 'package:material_ui/material_ui.dart';

import 'app/supabase_config.dart';
import 'app/app.dart';
import 'utils/privacy_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  await PrivacyMode.load();
  runApp(PrivacyMode(child: const MyApp()));
}
