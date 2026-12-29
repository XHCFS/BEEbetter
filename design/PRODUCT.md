# BEEbetter

A private journal that listens. You write or speak, and it understands how you felt from both what you said and how you sounded. It files every entry as a real file on your phone, finds anything you ever wrote by meaning, and helps you keep the habit with streaks, reminders and guided prompts. It has no account and no server: everything that touches your entries runs on the phone.

How it should feel: calm, warm and tactile, like a paper notebook that is quietly clever. Opening it should take less than a second, and recording a thought should take one tap.

## Journals

The app holds several journals, like user accounts on a computer. Each journal is a separate world:
- its own entries, calendar, streak, goals, guided routine and insights
- its own optional lock
- its own folder on disk (`journals/<journal-id>/`), so one journal can be exported, backed up or deleted alone

A person might keep "Me", "Work" and "Grief", or a couple might share one phone. A switcher at the top of the home screen moves between journals. The first journal is created during setup.

## Pillars

### 1. Capture
- **Write**: Markdown with a minimal toolbar, autosaved continuously, never a "save" button that can be missed.
- **Speak**: one tap records. A live waveform shows while recording. When recording stops, the app transcribes on the device and the transcript becomes editable text under the audio.
- **Photos**: attach from camera or gallery. They are copied into the entry's folder.
- **Quick capture without opening the app**: an Android home-screen widget (record, write, today's streak) and an app shortcut on long press.
- **Guided prompts**: when you don't know what to write, the app offers a prompt chosen for your goals, recent moods and what you engaged with before.

### 2. Understand
- **Mood from two signals**: a voice model reads how you sounded, and a text model reads what you said or wrote. They are shown together, and when they disagree the app says so ("you sounded calm, your words read as sad"). Words weigh more by default. You can always correct the mood, and your correction is what gets saved.
- **Insights**: mood over time, mood by weekday and time of day, the words and tags that come with each mood, and how journaling streaks relate to mood. Every chart says in one sentence what it shows.
- **Weekly reflection**: on Sunday, a short summary of the week, built on the phone from the week's entries and moods.

### 3. Find

Every way of moving through a journal leads to the same entries:
- **Calendar**: a month view per journal. Days with entries are marked with their mood colour. Tapping a day lists that day's entries by time.
- **Timeline**: a scrollable list of entries, newest first, grouped by day, with time, title, first line, mood and type.
- **The honeycomb**: the journal browser. Each cell is a day, tinted by its mood. Pinch to zoom from days to weeks, months and years (`design/MOTION.md`).
- **Search by meaning**: "times I was anxious about work" finds entries that never use those words. A small embedding model runs on the phone, next to plain full-text search.
- **Filters**: by mood, tag, type (voice, text, photo), date range, and prompt.
- **A real file manager**: every entry is a folder you could open without the app. Export the whole journal, or one entry, as a zip or as Markdown.

### 4. Guided journaling, goal-oriented

The journal is meant to work like a routine designed by a psychologist, adapted every day to the person.

**Onboarding examination** (skippable, can be retaken any time from settings):
- **Goals**: what the person wants from journaling, chosen from plain-language options like understand my feelings, feel calmer, get through something hard, feel more grateful, think more clearly about decisions, reach a personal goal, be kinder to myself, be more creative.
- **Baseline**: the WHO-5 Well-Being Index (5 questions, free to use). It is a starting point to compare against later, never a diagnosis, and the app says so.
- **Practicalities**: how much time a day (1, 5 or 15 minutes), preferred time of day, writing or speaking.

**Routines** come from the examination. Each goal maps to research-backed exercises, and each exercise names the study it comes from:

| Goal | Exercises | Research base |
|---|---|---|
| understand my feelings | expressive writing about emotions, emotion labelling | Pennebaker & Beall 1986; Lieberman et al. 2007 |
| get through something hard | expressive writing, 4 sessions of 15-20 minutes on consecutive days | Pennebaker 1997 |
| feel calmer | CBT thought record, worry postponement | Beck; Borkovec et al. 1983 |
| feel more grateful | three good things, gratitude list | Seligman et al. 2005; Emmons & McCullough 2003 |
| be kinder to myself | self-compassion letter | Neff 2003; Leary et al. 2007 |
| reach a personal goal | WOOP (wish, outcome, obstacle, plan), best possible self | Oettingen 2014; King 2001 |
| think more clearly | decision journal, values clarification | Wilson et al. (ACT); Cohen & Sherman 2014 |
| be more creative | free writing, morning pages | Cameron 1992 (popular, not clinical: labelled as such) |

**The daily prompt** is chosen fresh each day from:
- the person's goals and routine (which exercise is due, like day 3 of 4 of expressive writing)
- the moods of recent entries (after several low days, gentler prompts and self-compassion come first, and heavy exercises wait)
- the time of day and the time available
- what the person engaged with or skipped before (a skipped prompt type comes up less)
- variety (no prompt repeats within 30 days, and difficulty alternates)

The prompt appears on the home screen with one line saying why it was chosen ("you've had a heavy few days, so something lighter"). The person can take it, ask for another, or write freely.

**The prompt library** is rebuilt: every prompt carries its exercise, goal, difficulty (1-5), mood fit, time of day and a citation to the research or clinical source. Blog sources from the old library are replaced by primary sources where one exists. Prompts are available in each language the app supports.

**Safety**: when an entry reads as a crisis (strong hopelessness or self-harm language, detected on the phone), the app gently shows local help lines for the person's country, from a list bundled in the app. It never blocks writing and never sends anything anywhere.

### 5. Habit
- **Streaks that forgive**: any entry counts as a day, even one sentence or a 10-second voice note. Streak freezes are earned (one per 7-day streak, at most 2 held) and used automatically on a missed day. A broken streak is shown kindly, never as a failure.
- **Reminders**: a daily reminder at a time you choose, using local notifications only. Optionally a second, evening one.
- **Goals**: chosen at setup (like calm, creativity, gratitude, processing hard days). They steer which prompts appear.
- **Milestones**: first entry, 7, 30, 100 and 365 days, the first voice note, the first month reviewed. Later, the bee celebrates them.

### 6. Private
- No account, no analytics, no crash reporting, no fonts or images fetched at runtime.
- The only network use is a user-started download of transcription models, and the screen says plainly that nothing is sent.
- Optional app lock with fingerprint or face (`local_auth`).
- Entries live in app storage, and export is always one tap away.

## Visual language

The app should look like the artist's drawings came to life, so the bee mascot will fit without redesign:
- **Paper and ink**: a warm paper background (`#FBF7EF`) and ink-purple text and lines (`#2D1E3E`). Dark mode is ink night: background `#1B1325` and paper-coloured text.
- **Honey** (`#F2B33D`) is the one accent: primary buttons, today's cell, the streak.
- **Offset fills**: illustrations, mood chips and empty states use a flat pastel fill shifted 3-4 px from an ink outline, like a misregistered print.
- **Moods have colours** from one pastel family, each with an ink-safe contrast variant. Mood is never shown by colour alone: always with a word or an icon too.
- **Type**: one bundled font family with real weights, as a local asset. Large, generous sizes. Dynamic type up to 200% without breaking layout.
- **Shape**: soft corners (16-24), hexagons only where they mean something (days, the filing moment), never as decoration.

## Architecture

A new Flutter app, written from scratch. Nothing from the old code is kept unless it is the best way.

```
lib/
  main.dart
  app/          routing, theme, app lock
  design/       tokens.dart, motion.dart, shared widgets
  core/         journals, entry model, journal store (files), index (SQLite), export
  guide/        onboarding examination, routines, prompt library, daily prompt choice, safety
  ai/           transcriber (whisper.cpp), mood (voice + text + fusion), embeddings, model manager
  habit/        streaks, freezes, milestones, reminders
  features/     capture, entry, honeycomb, search, insights, setup, settings
android/        home-screen widget, app shortcuts
```

- **State**: Riverpod. No global singletons.
- **Heavy work**: transcription, inference, embedding and indexing run in background isolates. The UI thread does only UI.
- **Files are the truth.** The SQLite index (drift, FTS5 for text, plus a table of embedding vectors) can be deleted and rebuilt from the folder at any time.

### Entry on disk

```
journals/01JH8YQ2M3/journal.json            name, goals, routine, settings, baseline answers
journals/01JH8YQ2M3/2026/12/29/2026-12-29T21-14-03_a-long-walk/
  entry.md        front matter + body
  voice.m4a       optional
  photos/1.jpg    optional
```

```markdown
---
id: 01JH8Z3K6Q2V            # sortable unique id
created: 2026-12-29T21:14:03+01:00
edited: 2026-12-29T21:20:41+01:00
title: A long walk
prompt: What surprised you today?   # absent when not prompted
tags: [walk, work]
mood:
  chosen: calm              # what the user confirmed, absent until confirmed
  voice: {calm: 0.62, sad: 0.21, angry: 0.05, happy: 0.12}
  text: {sad: 0.48, calm: 0.30, ...}
transcript_model: whisper-small-q5
language: en
---
The body: what was written, then the transcript under a "Transcript" heading
```

### Contracts between the two builders

Claude owns `core/`, `ai/` and `guide/` (the selection logic and the prompt library). Astra owns `design/`, `features/`, `habit/` and `android/`. Each side codes against these interfaces, and fakes them in tests until the real one lands.

```dart
abstract interface class Journals {
  Stream<List<JournalInfo>> watch();
  Future<JournalId> create(JournalSettings settings);
  Future<void> update(JournalId id, JournalSettings settings);
  Future<void> delete(JournalId id);
}

abstract interface class Guide {
  Future<Routine> plan(JournalId journal, Examination answers);  // from onboarding
  Future<DailyPrompt> today(JournalId journal);   // prompt, exercise, and the one-line reason
  Future<DailyPrompt> another(JournalId journal, {required PromptId skipped});
}

abstract interface class JournalStore {   // one per journal
  Stream<List<EntrySummary>> watch(EntryQuery query);
  Future<Entry> load(EntryId id);
  Future<EntryId> save(EntryDraft draft);   // creates or updates, autosave calls it
  Future<void> delete(EntryId id);
  Future<File> export(ExportScope scope);
}

abstract interface class Search {
  Future<List<SearchHit>> search(String text, EntryQuery filters);  // meaning + words
}

abstract interface class Transcriber {
  Stream<TranscriptionProgress> transcribe(File audio, {String? language});
}

abstract interface class MoodReader {
  Future<MoodReading> read({String? text, File? audio});  // voice, text, fused, and whether they disagree
}

abstract interface class ModelManager {
  Stream<List<ModelInfo>> watch();          // bundled, downloadable, downloaded, in use
  Stream<double> download(ModelId id);      // the only network call in the app
  Future<void> remove(ModelId id);
}
```

## Done means

- Every flow works on a real Android phone: first launch, setup with and without the examination, several journals, calendar, timeline, daily prompt, write, speak, edit the mood, browse, zoom, search, insights, streak, reminder, widget, export, app lock.
- `flutter analyze` is clean, the tests pass, and the key flows have widget tests.
- Profiling shows no dropped frames in the key flows.
- Every screen works with TalkBack, at 200% text size, and in dark mode.
- Running with networking blocked loses nothing except model downloads.
