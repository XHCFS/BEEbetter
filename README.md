# BEEbetter

A private journal for Android. Write or speak, answer a short prompt when you want one, and see how you have been feeling over time. Everything stays on your phone.

[Website](https://xhcfs.github.io/beebetter/) | [Privacy policy](https://xhcfs.github.io/beebetter/privacy.html) | [Request a feature](https://github.com/XHCFS/beebetter/issues/new)

BEEbetter is coming soon to Google Play.

<p>
  <img src="store/screens/01-today.png" width="19%" alt="The Today page with a daily prompt">
  <img src="store/screens/02-typed.png" width="19%" alt="Writing an entry">
  <img src="store/screens/07-voice.png" width="19%" alt="A voice note on a disc, wound back by hand">
  <img src="store/screens/03-insights-month.png" width="19%" alt="Moods over a month">
  <img src="store/screens/04-journal.png" width="19%" alt="The journal as a honeycomb calendar">
</p>

## What it does

- **Writing and voice notes.** Entries are Markdown files. Voice notes are recorded on a disc that you turn by hand to go back and say something again. Background noise is turned down and the words are written out, both on the phone.
- **Adaptive prompts.** More than 300 prompts based on well-studied techniques, in packs you can edit and share.
- **Emotion tracking.** Log one emotion or several, or accept a suggestion read from what you wrote or said.
- **Insights.** Your week in a few sentences, moods up to a year back, the words that go with lighter and heavier days, and an old day to read again. What is shown, and in which order, draws on [published research](design/PRODUCT.md#insights).
- **Search.** Find entries by meaning, not only by exact words.
- **Habits.** Streaks and reminders are optional, and a plain mode turns them off.
- **Several journals.** Each one can be locked with your fingerprint, face or PIN.

## Promises

- **On device.** There are no accounts, servers, ads or trackers. The app downloads something only when you choose to add a transcription model.
- **No charge.** Every feature is free.
- **Open source.** The code is available under the MIT license.

## Building

You need Flutter 3.50.4 and the Android SDK. The app runs on Android 7.0 and later.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

`sh tools/test_models.sh` runs the tests that load the bundled models. It needs Linux.

The code is in `lib/`: `features` holds the pages, `guide` the prompts, `habit` the streaks, `ai` the on-device models, `core` and `app` the storage, reminders and navigation, and `design` the shared look. The full product description is in [design/PRODUCT.md](design/PRODUCT.md).

## Contributing

Contributions and feature requests are welcome. Open an [issue](https://github.com/XHCFS/beebetter/issues) to suggest a feature, report a problem or discuss a larger change before you start. For code, send a pull request to `main` with `flutter analyze` and `flutter test` passing.

## License

BEEbetter is released under the [MIT License](LICENSE). Some bundled material has its own terms:

- The Inter and Noto Sans fonts use the SIL Open Font License ([Inter](assets/fonts/OFL-Inter.txt), [Noto Sans](assets/fonts/OFL.txt)).
- The model that turns down background noise is made from [GTCRN](https://github.com/Xiaobin-Rong/gtcrn), under the [MIT License](assets/models/clean/LICENSE).
- The [WHO-5 questionnaire](assets/setup/who5.json) is from World Health Organization. *The World Health Organization-Five Well-Being Index (WHO-5)*. Geneva, 2024. WHO/UCN/MSD/MHE/2024.1. © WHO 2024, [CC BY-NC-SA 3.0 IGO](https://creativecommons.org/licenses/by-nc-sa/3.0/igo/). It is shown one item at a time, and no WHO endorsement is implied. See the [official English version](https://cdn.who.int/media/docs/default-source/mental-health/who-5_english-original4da539d6ed4b49389e3afe47cda2326a.pdf).

BEEbetter is a journal, not a medical device or a crisis service.
