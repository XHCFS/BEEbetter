# BEEbetter mobile design

The journal starts on Today. The first action is a blank entry, followed by a single optional question. A response keeps its original prompt. Skipping a prompt is a preference signal. Opening a prompt and backing out is not.

## Decisions and references

| Area | How it works | Design reference |
| --- | --- | --- |
| Navigation | Today, Journal and Insights stay in the same order. A labeled iOS tab bar or Material navigation bar becomes a rail in wide layouts. Writing is a task presented over the current destination. | [Apple tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars), [Android adaptive navigation](https://developer.android.com/develop/ui/compose/layouts/adaptive/build-adaptive-navigation) |
| Hierarchy | A greeting, primary action and one tinted prompt surface establish the reading order. Honey color roles adapt to light and dark environments. Serif type distinguishes the question from controls. | [Material color](https://developer.android.com/design/ui/mobile/guides/styles/color), [Apple typography](https://developer.apple.com/design/human-interface-guidelines/typography) |
| Input | Title and mood are optional. A user can combine text with a voice note, review it, and confirm or dismiss a model suggestion. Leaving with edits requires confirmation. | [Apple entering data](https://developer.apple.com/design/human-interface-guidelines/entering-data), [Apple buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) |
| Accessibility | The week strip uses a filled or outlined hexagon plus spoken date and count. Charts include explicit counts. Icon controls have named actions. No gesture is required to reveal guided mode. | [Android accessibility](https://developer.android.com/guide/topics/ui/accessibility/apps), [Apple accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) |

## Release checks still required

- Run dependency resolution, code generation, analysis and Flutter tests on the CI SDK. Exercise a clean install and both database upgrade paths on disposable data.
- On small Android and iOS phones, open the keyboard with large text, rotate, scroll to the final field, cancel a discard, save, reopen and edit. Verify navigation after returning from the editor. Repeat on a tablet and in split view.
- Check dark mode, bold and 200% text, reduced motion, TalkBack and VoiceOver. Measure text contrast and verify hit areas of at least 48 logical pixels on Android and 44 points on iOS.
- Deny and grant microphone access. Interrupt a recording, play the result, remove it, save and reopen offline. On real devices measure recording and model memory use, transition frame times and first inference latency.
- Verify prompt variety, date filters across midnight, empty ranges, a failed save and an unavailable model. Verify no private content appears in logs or network requests.
- Review storage and device backup behavior before using sensitive data. The SQLite database has no app-level encryption. Unsaved changes are held in memory and can be lost on process termination.

[Original Figma mockup](https://www.figma.com/make/a0ooqB8lcwNeAR2rx2voEZ/Journal-Entry-and-Mood-Tracking?node-id=0-1&t=XPoftNGkpBoiLCzV-1)
