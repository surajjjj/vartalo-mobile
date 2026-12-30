import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'push.dart';
import 'screens/blocked.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'state.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Anek Devanagari'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await initializeDateFormatting();
  final state = AppState(prefs: await SharedPreferences.getInstance(), tokens: SecureTokenStore());
  final push = state.push = Push(state);
  runApp(VartaloApp(state));
  state.start();
  push.start();
}

class VartaloApp extends StatefulWidget {
  const VartaloApp(this.state, {super.key});
  final AppState state;

  @override
  State<VartaloApp> createState() => _VartaloAppState();
}

class _VartaloAppState extends State<VartaloApp> with WidgetsBindingObserver {
  DateTime _left = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _left = DateTime.now();
      widget.state.live?.stop();
    }
    if (s == AppLifecycleState.resumed) {
      widget.state.live?.start();
      widget.state.push?.tell();
    }
    // Rights and announcements may have changed while the app was away.
    if (s == AppLifecycleState.resumed && widget.state.stage == Stage.ready && DateTime.now().difference(_left).inMinutes >= 5) widget.state.open();
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final s = widget.state;
            return MaterialApp(
              // A new login, organization or language starts from a clean first screen.
              key: ValueKey((lang, s.stage, s.tenant?.id)),
              title: Config.appName,
              debugShowCheckedModeBanner: false,
              theme: buildTheme(Brightness.light),
              darkTheme: buildTheme(Brightness.dark),
              themeMode: s.themeMode,
              locale: Locale(lang),
              supportedLocales: const [Locale('hi'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: switch (s.stage) {
                Stage.starting || Stage.loading => const _Splash(),
                Stage.loggedOut => const LoginScreen(),
                Stage.blocked => const BlockedScreen(),
                Stage.ready => const PushOpener(child: Shell()),
              },
            );
          },
        ),
      );
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Tones.of(context).rail,
        body: Center(
          child: Semantics(label: t('खुल रहा है', 'Loading'), child: const Mark(size: 84)),
        ),
      );
}
