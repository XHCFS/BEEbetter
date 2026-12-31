import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app/ports.dart';
import 'core/backup.dart';
import 'package:path_provider/path_provider.dart';

import 'app/local.dart';
import 'app/prefs.dart';
import 'app/shell.dart';
import 'app/warm.dart';
import 'design/keyboard_room.dart';
import 'design/tokens.dart';
import 'design/appearance.dart';
import 'features/capture/recorder.dart' show clearTakes;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Noto Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks([
      'Inter',
    ], await rootBundle.loadString('assets/fonts/OFL-Inter.txt'));
    yield LicenseEntryWithLineBreaks([
      'GTCRN',
    ], await rootBundle.loadString('assets/models/clean/LICENSE'));
  });
  final root = await getApplicationSupportDirectory();
  final ports = await LocalPorts.open(root);
  final prefs = await Prefs.open(root);
  final scope = ProviderContainer(
    overrides: [portsProvider.overrideWithValue(ports), prefsProvider.overrideWithValue(prefs)],
  );
  clearTakes().ignore();
  Backups.clear(root).ignore();
  await warm(scope);
  runApp(UncontrolledProviderScope(container: scope, child: const BeeBetter()));
}

class BeeBetter extends ConsumerStatefulWidget {
  const BeeBetter({super.key});
  @override
  ConsumerState<BeeBetter> createState() => _BeeBetterState();
}

class _BeeBetterState extends ConsumerState<BeeBetter> {
  late final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => const JournalGate())],
  );
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    routerConfig: router,
    // the change is faded as one picture, since on their own some words turn later than the page behind them
    themeAnimationDuration: Duration.zero,
    builder: (_, child) => ThemeFade(child: KeyboardRoom(child: child!)),
    title: 'BEEbetter',
    debugShowCheckedModeBanner: false,
    themeMode: ref.watch(appearanceProvider),
    theme: BeeTheme.theme(Brightness.light),
    darkTheme: BeeTheme.theme(Brightness.dark),
  );
}
