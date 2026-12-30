# BEEbetter

A free, private journal that listens, and a companion both to therapy and to ordinary life. Everything it suggests is backed by psychology research, because the point is to help people.

A private journal that listens. You write or speak, and it understands how you felt from what you said. It files every entry as a real file on your phone, finds anything you ever wrote by meaning, and helps you keep the habit with streaks, reminders and guided prompts. It has no account and no server: everything that touches your entries runs on the phone.

It is five things, each good enough to stand alone and better together: a written journal, a voice journal, prompts that adapt over the long term, an emotion tracker, and a habit tracker that adapts to its writer.

How it should feel: calm, warm and tactile, like a paper notebook that is quietly clever. Opening it should take less than a second, and recording a thought should take one tap.

## Adaptive everywhere

Every part of the app adapts to the person. One local component, the **context**, is computed on the phone and read by every feature.

**Signals in the context** (per journal):
- mood: today's, the last 7 and 30 days, its trend, and how often voice and words disagree
- habit: current streaks, days journaled in total, days since the last entry, time since setup, completed and skipped sets
- rhythm: the times of day and days of week the person usually writes, typical entry length, voice or text preference
- goals and routine progress: which exercises are done, due or paused
- engagement: prompts taken, skipped or asked to replace; features used or never touched

**What adapts**, at minimum:

| Part | How it adapts |
|---|---|
| daily set | size, difficulty and exercises follow mood, time available and routine progress. Low mood trend: lighter, gentler, self-compassion first. Stable good stretch: deeper work. |
| home screen | what comes first: the set, a resume of an unfinished entry, a comeback card after a gap, the weekly reflection on Sunday |
| reminders | timed to when the person actually writes, fewer after repeated dismissals, paused automatically after a week of silence, then one kind check-in |
| streak rules | freezes are offered more readily during low-mood stretches. A long gap brings a fresh start, not a reset count in red. |
| copy and tone | warmer and shorter on hard days, more playful on good ones |
| insights | appear only when there is enough data to say something true, and surface what changed rather than everything |
| capture | opens straight into voice or text, whichever the person uses more at that time of day |
| colours | the honeycomb and accents shift gently with the journal's recent mood, never so much that text loses contrast |
| onboarding depth | new users see fewer features at first. Packs, filters and advanced settings appear as days journaled grow, and can be opened early from settings. |
| the bee (later) | her expression and lines follow mood and streak |

**Rules for adapting**:
- Every adaptation the person can notice says why in one line ("lighter today, since the last few days were heavy").
- The person can always override it, and the override is remembered.
- Adaptation never uses guilt, fear of loss or dark patterns, and never hides the plain journal.
- All of it runs on the phone, and plain journal mode turns off every habit-related adaptation.
- The rules are simple, written down and tested, not an opaque model, so they can be checked against the research they cite.

## Journals

The app holds several journals, like user accounts on a computer. Each journal is a separate world:
- its own entries, calendar, streak, goals, guided routine and insights
- its own optional lock, which also covers open pages and the recent apps preview
- its own folder on disk (`journals/<journal-id>/`), so one journal can be exported, backed up or deleted alone

A person might keep "Me", "Work" and "Grief", or a couple might share one phone. A switcher at the top of the home screen moves between journals. The first journal is created during setup.

## Pillars

### 1. Capture
- **Write**: Markdown with a minimal toolbar, autosaved continuously, never a "save" button that can be missed.
- **Speak**: one tap records. A disc turns under a needle, and the voice fills its groove with honey, one cell every quarter of a second, larger for louder words. A hand on the disc winds back and ahead, with the voice heard and its words felt as they pass. Recording from any point replaces what comes next, like on a tape, the rest can be cut off, and both can be undone. The background is turned down on the device. When the note is kept, the app transcribes on the device and the transcript becomes editable text under the audio.
- **Photos**: attach from camera or gallery. They are copied into the entry's folder.
- **Quick capture without opening the app**: an Android home-screen widget (record, write, today's streak) and an app shortcut on long press.
- **Guided prompts**: when you don't know what to write, the app offers a prompt chosen for your goals, recent moods and what you engaged with before.

### 2. Understand
- **Mood from two signals**: a voice model reads how you sounded, and a text model reads what you said or wrote. They are shown together, and when they disagree the app says so ("you sounded calm, your words read as sad"). Words weigh more by default. You can always correct the mood, and your correction is what gets saved.
- **Insights**: what the entries say, drawn as cells of a hive. See [Insights](#insights) below.

#### Insights

Each card says what was found in one sentence, then shows it. A card with nothing true to say stays away. The page runs from what is easiest to take in, through what can be used, to something good to end on:

| Order | Card | Why it is here |
|---|---|---|
| 1 | **Your week**, told in a few sentences, with a cell for each day | People open mood apps to reflect on what is going on now, and short time frames help most when mood is low [1, 2]. |
| 2 | **Mood**: 30 days, 6 months or a year, one cell per day or month | People like to see past moods laid out as a calendar [1]. The average level of mood says more about wellbeing than any measure of its ups and downs, so there is no stability or balance score [3]. |
| 3 | **What you felt**, as a cluster of cells, with closer words for a broad feeling | Telling feelings apart in exact words goes with handling them better [4]. The number of different feelings is only counted, never praised, as its link to health is disputed [5]. |
| 4 | **What goes with lighter days**, then heavier ones | Noticing which activities go with better moods is the first step of behavioural activation [6]. The card says that it shows no cause. |
| 5 | **After a heavy day**: how often a lighter one followed | Low feelings that persist go with low self-esteem and depression [7], so it is worth seeing that they pass. It counts the heavy days that were written after, and is shown only when a lighter one was usual, so it never says the opposite to someone who is struggling. |
| 6 | **Your rhythm**: time of day, weekdays and a better reminder time | Practical, so it comes after the feelings. |
| 7 | **How your prompts adapt**: the depth reached and what opens the next step, the kinds answered most, the kinds resting (with a way to bring them back) | Every adaptation says why. |
| 8 | **A day to revisit**: a lighter entry from at least two weeks ago, or from this date in an earlier year | People enjoy rereading ordinary days more than they expect to [8]. |

Rules:
- A difference is named only when it is larger than chance would explain (two standard errors, and at least 25 points between shares).
- Entries that sound like a crisis are never quoted back and give no words. The bee stays away in a heavy week.
- Feedback like this did not add to the effect of depression treatment in a trial [9], so the app never claims to treat anything.

Sources:
1. Schueller et al. 2021, *JMIR Mental Health*, [interviews on mood-tracking apps](https://mental.jmir.org/2021/8/e29368)
2. Polhemus et al. 2022, *JMIR Human Factors*, [reviews of tracking apps for depression](https://humanfactors.jmir.org/2022/4/e40133)
3. Dejonckheere et al. 2019, *Nature Human Behaviour*, [complex affect dynamics](https://www.nature.com/articles/s41562-019-0555-0)
4. Kashdan, Barrett and McKnight 2015, *Current Directions in Psychological Science*, [emotion differentiation](https://www.researchgate.net/publication/273507040_Unpacking_Emotion_Differentiation)
5. Brown and Coyne 2017, *Journal of Experimental Psychology: General*, [a critique of emodiversity](https://pure.rug.nl/ws/files/41956199/Emodiversity_Robust_Predictor_of_Outcomes_or_Statistical_Artifact.pdf)
6. Cuijpers et al. 2007, *Clinical Psychology Review*, [behavioural activation](https://pubmed.ncbi.nlm.nih.gov/17184887/)
7. Kuppens et al. 2010, *Psychological Science*, [emotional inertia](https://ppw.kuleuven.be/okp/_pdf/Kuppens2010EIAPM.pdf)
8. Zhang et al. 2014, *Psychological Science*, [the value of rediscovery](https://www.researchgate.net/publication/265174267_A_Present_for_the_Future_The_Unexpected_Value_of_Rediscovery)
9. Bastiaansen et al. 2020, *Psychological Medicine*, [the ZELF-i trial](https://www.cambridge.org/core/journals/psychological-medicine/article/an-evaluation-of-the-efficacy-of-two-addon-ecological-momentary-intervention-modules-for-depression-in-a-pragmatic-randomized-controlled-trial-zelfi/01D099D952F5BA8B3364F9A96E5D23E5)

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

**The daily set**: each day the routine offers a small set of prompts (1 to 5, sized to the time the person chose), not just one. Completing the set completes the day. Prompts in a set build on each other, like a warm-up, the main exercise, and a closing reflection.

**Prompt packs**, like Anki decks:
- **Built-in packs, one per goal, written to be exhaustive**: enough prompts for months without repeats, covering every exercise for that goal, at every difficulty, for every mood state. Each prompt cites its source. This is the most important content in the app and is written and reviewed with care.
- **Make your own**: create a pack inside the app (name, description, prompts, optional order and schedule), use it in any journal, and export it as one `.beepack` file to share.
- **Get packs**: import a `.beepack` file from the phone or from a link. Packs contain only prompts, never entries, so importing one sends nothing about the person. A pack is shown in full, with its author, before it is added.
- Several packs can be active in one journal. The daily set draws from all of them according to the routine.

**For therapy**:
- **Session notes**: before a therapy session, the app gathers the entries, moods and themes since the last session into one page the person can read, edit and choose to share. Sharing is the person's own act (export or the phone's share sheet).
- Packs can be built by a therapist and handed to a client as a `.beepack` file, like homework.
- The app says plainly that it is a companion, not a treatment and not a crisis service.

**Safety**: when an entry reads as a crisis (strong hopelessness or self-harm language, detected on the phone), the app gently shows local help lines for the person's country, from a list bundled in the app. It never blocks writing and never sends anything anywhere.

### 5. Habit

Habit features exist to help people come back, borrowing what works from Duolingo, but never by shame or guilt. Research on habit formation favours small daily actions, cues and forgiving streaks.
- **Streaks that forgive**: any entry counts as a day, even one sentence or a 10-second voice note. Streak freezes are earned (one per 7-day streak, at most 2 held) and used automatically on a missed day. A broken streak is shown kindly, never as a failure.
- **Reminders**: a daily reminder at a time you choose, using local notifications only. Optionally a second, evening one.
- **Goals**: chosen at setup (like calm, creativity, gratitude, processing hard days). They steer which prompts appear.
- **Two streaks**: the journal streak (any entry counts) and the prompt streak (the daily set completed). Each can be turned off on its own.
- **Gentle comeback**: after a missed day, the next notification invites rather than warns ("one sentence is enough today").
- **Milestones**: first entry, 7, 30, 100 and 365 days, the first voice note, the first month reviewed. Later, the bee celebrates them.

**Plain journal mode**: one switch in settings, and also offered at setup, turns off every habit feature at once (streaks, daily sets, reminders, milestones, celebrations). The app then behaves as a standard, fully featured journal. Each habit feature also has its own switch. Settings are grouped plainly (Journal, Guidance, Habits, Voice and models, Privacy, Appearance), searchable, and every switch says in one line what it does.

### 6. Private
- No account, no analytics, no crash reporting, no fonts or images fetched at runtime.
- The only network use is a user-started download of transcription models, and the screen says plainly that nothing is sent.
- Optional app lock with fingerprint or face (`local_auth`).
- Entries live in app storage, and export is always one tap away.

## Visual language

**Never overwhelming.** The app has many features, and the person should feel few of them at a time:
- **One main action per screen**, clearly the biggest thing on it. Everything else is secondary or one step away.
- **The home screen shows at most three things**: usually the day's set, one adaptive card (resume, comeback or reflection), and the way to capture.
- **Three tabs at most** in the main navigation: Today, Journal (calendar, timeline, honeycomb, search in one place), and Insights. Settings, packs and models live behind the profile.
- **Progressive disclosure**: features appear as they become useful (see Adaptive everywhere). A new user meets writing, speaking and the daily set, nothing else.
- **Setup under two minutes**: the examination is short, every step is skippable, and good defaults cover everything skipped.
- **Quiet by default**: at most one notification a day, no badges, no red dots, no counters that demand attention.
- **Fewer choices**: sensible defaults over options. A setting exists only when people genuinely differ on it.
- **Every screen is checked** by asking what can be removed before asking what can be added.

**Playful, but modern and professionally designed.** The rule that keeps both: play lives in a few chosen places, and everything else is restrained.
- **Play lives in**: the hand-drawn illustrations and the bee, motion (springs, the filing moment, celebrations), micro-copy, empty states, milestones, and the offset-fill mood chips.
- **Restraint everywhere else**: the chrome (bars, lists, settings, forms, the editor) is quiet, precise and consistent. One type scale, one 4-point spacing grid, aligned edges, generous whitespace, no ornament on screens where people write or read.
- **The writing surface is sacred**: while writing, nothing moves, nothing decorates, nothing distracts.
- **Play steps back on hard days**: celebrations and jokes are muted when the context shows a heavy stretch, and the app is simply calm.
- **The bar**: the polish of Apple's own apps and Things 3, the warmth of Duolingo and Headspace, and none of the clutter of either.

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
  guide/        context (the adaptive signals), onboarding examination, routines, prompt packs (built-in and .beepack), daily set choice, session notes, safety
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

abstract interface class Context {
  Stream<JournalContext> watch(JournalId journal);   // the adaptive signals, read by every feature
}

abstract interface class Guide {
  Future<Routine> plan(JournalId journal, Examination answers);  // from onboarding
  Future<DailySet> today(JournalId journal);       // the day's prompts, each with its exercise and the one-line reason
  Stream<List<PromptPack>> packs();
  Future<PromptPack> importPack(File beepack);
  Future<File> exportPack(PackId id);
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

- Every flow works on a real Android phone: first launch, setup with and without the examination, several journals, calendar, timeline, daily set, making and importing a pack, plain journal mode, write, speak, edit the mood, browse, zoom, search, insights, streak, reminder, widget, export, app lock.
- `flutter analyze` is clean, the tests pass, and the key flows have widget tests.
- Profiling shows no dropped frames in the key flows.
- Every screen works with TalkBack, at 200% text size, and in dark mode.
- Running with networking blocked loses nothing except model downloads.
