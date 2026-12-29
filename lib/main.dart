import 'journal/profile.dart';
import 'journal/setup.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/database/app_database.dart';
import 'journal/home.dart';
import 'journal/journal.dart';
import 'prompting_system/services/prompt_initalizer.dart';

void main() => runApp(const BeeBetter());

class BeeBetter extends StatelessWidget {
  const BeeBetter({super.key});

  ThemeData theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xffda8c11),
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: colors,
      useMaterial3: true,
      scaffoldBackgroundColor: colors.surface,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: const FilledButtonThemeData(
        style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 52))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BEEbetter',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    home: const Startup(),
  );
}

class Startup extends StatefulWidget {
  const Startup({super.key});
  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late Profile profile;
  late Future<Journal> opening = open();
  Future<Journal> open() async {
    final db = AppDatabase();
    try {
      final users = await db.select(db.user).get();
      final id = users.isEmpty
          ? await db.into(db.user).insert(UserCompanion.insert(name: 'User'))
          : users.first.id;
      try {
        await PromptInitializationService(db).initializePromptsFromJson(
          await rootBundle.loadString('assets/prompts.json'),
        );
      } catch (_) {
        // A missing prompt pack must never block access to existing entries.
      }
      final journal = Journal(db, id);
      profile = await journal.loadProfile();
      return journal;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Journal>(
    future: opening,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        final journal = snapshot.requireData;
        if (!profile.configured) {
          return Setup(
            journal: journal,
            initial: profile,
            onSaved: (p) => setState(() => profile = p),
          );
        }
        return Home(journal: journal, initial: profile);
      }
      return Scaffold(
        body: Center(
          child: snapshot.hasError
              ? FilledButton(
                  onPressed: () => setState(() => opening = open()),
                  child: const Text('Couldn’t open journal. Try again'),
                )
              : const CircularProgressIndicator(),
        ),
      );
    },
  );
}
