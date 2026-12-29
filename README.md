# BEEbetter

A Flutter journal with text, voice notes, guided reflection and optional mood suggestions.

## Development

Use the Flutter version in the [workflow](.github/workflows/flutter_ci_cd.yml) and a native Android or iOS target.

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter run
```

The current interface starts in `lib/main.dart` and `lib/journal/`. Journal storage uses Drift and SQLite. A saved recording is stored alongside the record in a separate table so history queries do not read audio blobs.

Guided reflection ranks a local library of 50 questions. The text model uses the bundled English vocabulary. For entries with text and audio, the suggestion uses text. For voice alone, analysis uses up to the first 30 seconds of a recording of up to five minutes. The user decides whether to keep the suggestion.

See the [design rationale and release checklist](design/README.md) for platform guidance, limitations and outstanding device checks.
