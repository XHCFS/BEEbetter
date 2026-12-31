import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/prefs.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/app/widgets.dart';
import 'package:beebetter/features/capture/recorder.dart';
import 'package:beebetter/features/capture/writing.dart';
import 'package:beebetter/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Ports extends Preview {
  @override
  Future<bool> authenticate() async => true;
}

void main() {
  const channel = MethodChannel('beebetter/widget');
  late _Ports ports;
  // what was tapped, and what was left on the home screen
  String? asked;
  Map<Object?, Object?>? left;
  setUp(() {
    ports = _Ports();
    asked = left = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'keep') left = call.arguments as Map;
      if (call.method != 'take') return null;
      final what = asked;
      asked = null;
      return what;
    });
  });
  tearDown(() => ports.dispose());

  Future<void> start(WidgetTester t, {JournalSettings settings = const JournalSettings('Me')}) async {
    await ports.create(settings);
    await t.pumpWidget(ProviderScope(overrides: [portsProvider.overrideWithValue(ports)], child: const BeeBetter()));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String what) async {
    asked = what;
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(channel.name, channel.codec.encodeMethodCall(const MethodCall('tap')), (_) {});
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  void leave(WidgetTester t) {
    for (final s in const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
  }

  void comeBack(WidgetTester t) {
    for (final s in const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
  }

  testWidgets('A tap opens an empty page or the prompt, also when it started the app', (t) async {
    asked = 'write';
    await start(t);
    expect(t.widget<Writing>(find.byType(Writing)).prompt, isNull);
    Navigator.of(t.element(find.byType(Writing))).pop();
    await t.pumpAndSettle();
    await tap(t, 'prompt');
    expect(t.widget<Writing>(find.byType(Writing)).prompt, (await ports.today((await ports.watch().first).first.id)).first.content);
  });

  testWidgets('A tap works over the settings, and a second one leaves a recording alone', (t) async {
    await start(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await tap(t, 'record');
    expect(find.byType(VoiceRecorder), findsOneWidget);
    await tap(t, 'write');
    await tap(t, 'speak');
    expect(find.byType(VoiceRecorder), findsOneWidget);
    expect(find.byType(Writing), findsNothing);
    Navigator.of(t.element(find.byType(VoiceRecorder))).pop();
    await t.pumpAndSettle();
    expect(find.byType(VoiceRecorder), findsNothing);
  });

  testWidgets('The journal used last opens again, as the prompt on the home screen is from it', (t) async {
    await ports.create(const JournalSettings('First'));
    final prefs = Prefs()..write('journal', await ports.create(const JournalSettings('Second')));
    await t.pumpWidget(ProviderScope(
      overrides: [portsProvider.overrideWithValue(ports), prefsProvider.overrideWithValue(prefs)],
      child: const BeeBetter(),
    ));
    await t.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
  });

  testWidgets('A locked journal opens first, and forgets the tap when it stays locked', (t) async {
    asked = 'write';
    await start(t, settings: const JournalSettings('Me', locked: true));
    expect(find.byType(Writing), findsNothing);
    leave(t);
    await t.pump();
    comeBack(t);
    await t.pumpAndSettle();
    await t.tap(find.text('Unlock'));
    await t.pumpAndSettle();
    expect(find.byType(Writing), findsNothing);

    leave(t);
    await t.pump();
    comeBack(t);
    await tap(t, 'write');
    expect(find.byType(Writing), findsNothing);
    await t.tap(find.text('Unlock'));
    await t.pumpAndSettle();
    expect(find.byType(Writing), findsOneWidget);
  });

  test('The home screen gets no prompt of a locked journal', () async {
    final guide = _Guide();
    await leavePrompts(guide, (id: 'a', settings: const JournalSettings('Me')));
    expect(left!['days'], {'2026-12-31': 'Today’s set is complete. You can keep writing freely.', '2027-01-01': 'Secret?'});
    await leavePrompts(guide, (id: 'a', settings: const JournalSettings('Me', locked: true)));
    expect(left!['days'], isEmpty);
    await leavePrompts(guide, (id: 'a', settings: const JournalSettings('Me', plain: true)));
    expect(left, {'days': isEmpty, 'rest': 'What’s on your mind?'});
  });
}

class _Guide extends Preview {
  @override
  Future<Map<String, String?>> ahead(JournalId journal) async => const {'2026-12-31': null, '2027-01-01': 'Secret?'};
}
