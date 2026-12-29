import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'content.dart';
import 'scope.dart';
import 'screen_home.dart';
import 'theme.dart';
import 'voice.dart';

/// صديقي — تطبيق تابلت عربي لدعم جلسات أطفال التوحد وفرط الحركة.
/// © 2026 عمر كريم
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final content = await AppContent.load();
  final state = AppState();
  await state.load();
  final voice = VoiceService(state);
  await voice.init();
  runApp(SadeeqiApp(state: state, content: content, voice: voice));
}

class SadeeqiApp extends StatelessWidget {
  final AppState state;
  final AppContent content;
  final VoiceService voice;
  const SadeeqiApp({super.key, required this.state, required this.content, required this.voice});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      content: content,
      voice: voice,
      child: MaterialApp(
        title: 'صديقي',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeScreen(),
      ),
    );
  }
}
