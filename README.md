# BEEbetter v2

**This branch is a session-only UI preview. Closing the app clears the preview journals, answers and entries. Use sample data.** The previous implementation remains on the local `journal` branch.

## Run locally

Use Flutter 3.50.4 as pinned in the [workflow](.github/workflows/flutter_ci_cd.yml).

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d linux
```

With a populated package cache, use `flutter pub get --offline` and add `--no-pub` to the other commands.

## Integration

- `lib/main.dart` installs the session adapter from `lib/app/preview.dart`. Replace the Riverpod override for `portsProvider` to connect production services. The temporary interfaces are in `lib/app/ports.dart`.
- Setup collects goals, the optional WHO-5, daily time and capture preferences. Plain journals bypass planning. The preview guide supplies example prompts and reasons. Real exercise selection, source citations and routine progress belong to the guide implementation.
- Today switches journals and opens setup. The lock requests device authentication on supported platforms. On a shared device anyone authorized by that device can unlock it.
- Journal presents the same entries through Honeycomb, Calendar, Timeline and local substring search. The text editor autosaves to the active preview store. File persistence, transcription, semantic search and persistent habit state await integration.

See the [product specification](design/PRODUCT.md) and [motion specification](design/MOTION.md) for the full release scope.

## Asset notices

The bundled Noto Sans font is distributed under the [SIL Open Font License](assets/fonts/OFL.txt). The [WHO-5 questionnaire](assets/setup/who5.json) carries a separate license. World Health Organization. *The World Health Organization-Five Well-Being Index (WHO-5)*. Geneva, 2024. WHO/UCN/MSD/MHE/2024.1. © WHO 2024. The one-item-at-a-time presentation is shared under [CC BY-NC-SA 3.0 IGO](https://creativecommons.org/licenses/by-nc-sa/3.0/igo/). No WHO endorsement is implied. [Official English instrument](https://cdn.who.int/media/docs/default-source/mental-health/who-5_english-original4da539d6ed4b49389e3afe47cda2326a.pdf).
