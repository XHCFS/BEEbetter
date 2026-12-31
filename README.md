# BEEbetter

I've found that journaling apps on Android always have some sort of paywall or account, or don't have the features I want, so I decided I would build one. It's free, there's no account, and everything happens on your phone.

I'm currently working on getting it into the Play Store but that will take a bit. There's a [website](https://xhcfs.github.io/beebetter/) with a voice recorder you can play with, and a [privacy policy](https://xhcfs.github.io/beebetter/privacy.html).

<p>
  <img src="store/screens/01-today.png" width="16%" alt="The Today page with a daily prompt">
  <img src="store/screens/02-typed.png" width="16%" alt="Writing an entry">
  <img src="store/screens/07-voice.png" width="16%" alt="A voice note on a disc, wound back by hand">
  <img src="store/screens/03-insights-month.png" width="16%" alt="Moods over a month">
  <img src="store/screens/04-journal.png" width="16%" alt="The journal as a honeycomb calendar">
  <img src="store/screens/08-widgets.png" width="16%" alt="The three widgets on a home screen">
</p>

## What I wanted from it

- A mood tracker that lets me use more complex emotion models, such as Plutchik's wheel. There's also a mood meter, a feelings wheel and six plain moods.
- Voice notes, since I would usually use the WhatsApp "You" chat to do my journaling for the day. You record on a disc that you turn with your finger to listen back or record over what you said, and the background noise is turned down.
- On device transcription of those voice notes with whisper.cpp. You download a model for it in the settings (78 MB for the smallest one).
- A set of prompts each day to get me writing for that day. There are 327 of them, each with a note on where it comes from, and you can write your own prompt packs and share them as `.beepack` files.
- A Markdown editor that lets me link to other entries with `[[title]]` and write down emotions as I go, like `:anxious:` or `:anxious 7:`.
- An automatic guess of my mood from what I wrote and from my tone of voice. It gets it wrong sometimes, so what you pick always wins.
- A less invasive "Duolingo" style habit tracker. It sends you reminders, and it stops if you're away for a week (maybe you just don't want to journal).
- Several journals that are kept separate, for different goals. You can lock any of them.
- Widgets for the home screen. One is the disc and starts a voice note, one opens an empty page, and one has the prompt of the day on it.
- Backups. Everything goes into one file with a password on it, and you can bring it back on another phone. If you have a VPS or a home server the app can also save there [by itself](#saving-to-your-own-server).

It also has insights, which tell you things like which month was the heaviest, and only when the difference is bigger than you would get by chance. The research behind that is in [design/PRODUCT.md](design/PRODUCT.md#insights). Search works by meaning, so looking for "money worries" can find the night you wrote about rent.

## What it doesn't do

- It doesn't sync, so you can't keep the same journal on two phones at once. Until you make a backup or set up a server, your phone has the only copy.
- It only guesses moods from English text. I want it to do that in Arabic too, since that's my second language.
- It shows help lines when an entry sounds like you're in a bad place, but it only knows the English phrases for that and it can miss them. It's a journal, so please don't use it as a medical device or a crisis service.
- There's no iPhone version.

## How entries are saved

Every entry is a folder with a Markdown file in it, plus its voice notes and pictures.

```
2026/12/30/2026-12-30T22-31-38_walk-home/
  entry.md
  voice/1798662698356424.wav
```

The top of `entry.md` has the date, the title, the prompt you answered and the mood. Under that is what you wrote.

You can export a journal as a zip of exactly these files. A backup is encrypted, and if you ever want to open one without the app there's a small script for it, which asks you for the password:

```sh
pip install cryptography
python3 tools/open_backup.py beebetter-2026-12-31.beebackup out.zip
```

If you forget the password there's no way to get it back. I can't open it either.

Restoring only adds what's missing. If an entry says something else in the backup than on your phone, you end up with both versions of it.

## Saving to your own server

The app can save to any folder that speaks WebDAV over https, for example one on Nextcloud (with an app password, at `https://cloud.example.com/remote.php/dav/files/you/beebetter/`). It's all encrypted on your phone before it's sent, and the server only gets files with random looking names that it can't read.

If you don't have something like that running, [rclone](https://rclone.org/commands/rclone_serve_webdav/) is enough. On the server:

```sh
sudo apt install rclone apache2-utils
mkdir -p ~/beebetter/journal
htpasswd -B -c ~/beebetter.login me
rclone serve webdav ~/beebetter --addr 127.0.0.1:8080 --htpasswd ~/beebetter.login
```

That only listens on the server itself, so it needs something in front of it for https. If you use Tailscale, `tailscale serve --bg 8080` does it and only your own devices can reach it. With a domain, this is enough for Caddy:

```
journal.example.com {
  reverse_proxy 127.0.0.1:8080
}
```

Then in the app go to Settings, Backup and restore, Save to your own server, and type in `https://journal.example.com/journal/` (with Tailscale it's the address that command prints, plus `journal/`). It saves after you leave the app, on Wi-Fi unless you say otherwise. Android decides the exact moment, so it can take a while.

To open what's on the server without the app, copy the folder and give it to the same script with `python3 tools/open_backup.py journal out`.

## Building it

You need Flutter 3.50.4 and the Android SDK, and it runs on Android 7.0 and later.

```sh
flutter pub get
flutter run
```

Before you send a change, run `flutter analyze` and `flutter test`, and if you touched the backups `./gradlew :app:testDebugUnitTest` in `android/`. There's also `sh tools/test_models.sh`, which tests the bundled models and only works on Linux.

The code is in `lib/`:

| Folder | What's in it |
|---|---|
| `features` | the pages |
| `guide` | prompts, and how they're picked |
| `habit` | streaks |
| `ai` | the models that run on the phone |
| `core`, `app` | storage, reminders and navigation |
| `design` | colours, motion and the honeycomb |

The backups, the server and the widgets are in Kotlin, in `android/app/src/main/kotlin`.

## Contributing

If there's something you want in it, or something is broken, open an [issue](https://github.com/XHCFS/beebetter/issues). For code, send a pull request to `main`. If it's a big change, open an issue first so we can talk about it.

This was a university project that we were writing and never got to finish, and I picked it back up a year and a half later. The bees are my drawings, they're there for good morale, and I plan on adding more of them.

## License

It's under the [MIT License](LICENSE). Some of the things bundled with it have their own terms:

- The Inter and Noto Sans fonts use the SIL Open Font License ([Inter](assets/fonts/OFL-Inter.txt), [Noto Sans](assets/fonts/OFL.txt)).
- The model that turns down background noise is made from [GTCRN](https://github.com/Xiaobin-Rong/gtcrn), under the [MIT License](assets/models/clean/LICENSE).
- The [WHO-5 questionnaire](assets/setup/who5.json) is from World Health Organization. *The World Health Organization-Five Well-Being Index (WHO-5)*. Geneva, 2024. WHO/UCN/MSD/MHE/2024.1. © WHO 2024, [CC BY-NC-SA 3.0 IGO](https://creativecommons.org/licenses/by-nc-sa/3.0/igo/). It is shown one item at a time, and no WHO endorsement is implied. See the [official English version](https://cdn.who.int/media/docs/default-source/mental-health/who-5_english-original4da539d6ed4b49389e3afe47cda2326a.pdf).
