/// A feeling word placed on the two axes of everyday mood (Russell's circumplex)
/// and on the six core feelings of Willcox's feelings wheel.
/// Plutchik's eight basic emotions reuse these words, see [plutchik].
typedef Emotion = ({String word, bool pleasant, bool energetic, String core});

/// The four corners of the mood meter, as pleasant and energetic.
const corners = [
  (pleasant: true, energetic: true, label: 'Pleasant, high energy'),
  (pleasant: true, energetic: false, label: 'Pleasant, low energy'),
  (pleasant: false, energetic: true, label: 'Unpleasant, high energy'),
  (pleasant: false, energetic: false, label: 'Unpleasant, low energy'),
];

/// Core feelings of the wheel, in its order around the circle.
const cores = ['joyful', 'powerful', 'peaceful', 'sad', 'mad', 'scared'];

const List<Emotion> emotions = [
  // pleasant, high energy
  (word: 'happy', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'joyful', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'excited', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'playful', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'amazed', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'hopeful', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'proud', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'confident', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'inspired', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'energised', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'determined', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'surprised', pleasant: true, energetic: true, core: 'joyful'),
  // pleasant, low energy
  (word: 'calm', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'content', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'relaxed', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'relieved', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'grateful', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'safe', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'loved', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'tender', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'satisfied', pleasant: true, energetic: false, core: 'powerful'),
  (word: 'respected', pleasant: true, energetic: false, core: 'powerful'),
  (word: 'thoughtful', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'neutral', pleasant: true, energetic: false, core: 'peaceful'),
  // unpleasant, high energy
  (word: 'anxious', pleasant: false, energetic: true, core: 'scared'),
  (word: 'worried', pleasant: false, energetic: true, core: 'scared'),
  (word: 'scared', pleasant: false, energetic: true, core: 'scared'),
  (word: 'nervous', pleasant: false, energetic: true, core: 'scared'),
  (word: 'overwhelmed', pleasant: false, energetic: true, core: 'scared'),
  (word: 'stressed', pleasant: false, energetic: true, core: 'scared'),
  (word: 'angry', pleasant: false, energetic: true, core: 'mad'),
  (word: 'frustrated', pleasant: false, energetic: true, core: 'mad'),
  (word: 'irritated', pleasant: false, energetic: true, core: 'mad'),
  (word: 'jealous', pleasant: false, energetic: true, core: 'mad'),
  (word: 'disgusted', pleasant: false, energetic: true, core: 'mad'),
  (word: 'restless', pleasant: false, energetic: true, core: 'scared'),
  // unpleasant, low energy
  (word: 'sad', pleasant: false, energetic: false, core: 'sad'),
  (word: 'lonely', pleasant: false, energetic: false, core: 'sad'),
  (word: 'hurt', pleasant: false, energetic: false, core: 'sad'),
  (word: 'disappointed', pleasant: false, energetic: false, core: 'sad'),
  (word: 'hopeless', pleasant: false, energetic: false, core: 'sad'),
  (word: 'guilty', pleasant: false, energetic: false, core: 'sad'),
  (word: 'ashamed', pleasant: false, energetic: false, core: 'sad'),
  (word: 'tired', pleasant: false, energetic: false, core: 'sad'),
  (word: 'drained', pleasant: false, energetic: false, core: 'sad'),
  (word: 'bored', pleasant: false, energetic: false, core: 'sad'),
  (word: 'numb', pleasant: false, energetic: false, core: 'sad'),
  (word: 'confused', pleasant: false, energetic: false, core: 'scared'),
  // the rest of Plutchik's wheel
  (word: 'serene', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'ecstatic', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'accepting', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'trusting', pleasant: true, energetic: false, core: 'peaceful'),
  (word: 'admiring', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'apprehensive', pleasant: false, energetic: true, core: 'scared'),
  (word: 'terrified', pleasant: false, energetic: true, core: 'scared'),
  (word: 'distracted', pleasant: false, energetic: false, core: 'scared'),
  (word: 'pensive', pleasant: false, energetic: false, core: 'sad'),
  (word: 'grieving', pleasant: false, energetic: false, core: 'sad'),
  (word: 'loathing', pleasant: false, energetic: true, core: 'mad'),
  (word: 'annoyed', pleasant: false, energetic: true, core: 'mad'),
  (word: 'furious', pleasant: false, energetic: true, core: 'mad'),
  (word: 'interested', pleasant: true, energetic: true, core: 'powerful'),
  (word: 'expectant', pleasant: true, energetic: true, core: 'joyful'),
  (word: 'vigilant', pleasant: false, energetic: true, core: 'scared'),
];

/// Plutchik's eight basic emotions in their order around his wheel, each felt mild, plain or intense.
/// Colours follow his wheel, lightened so dark text stays readable on them.
const plutchik = [
  (name: 'joy', words: ['serene', 'joyful', 'ecstatic'], color: 0xffffe37a),
  (name: 'trust', words: ['accepting', 'trusting', 'admiring'], color: 0xffb5e8a0),
  (name: 'fear', words: ['apprehensive', 'scared', 'terrified'], color: 0xff7ccb9c),
  (name: 'surprise', words: ['distracted', 'surprised', 'amazed'], color: 0xff96d6ea),
  (name: 'sadness', words: ['pensive', 'sad', 'grieving'], color: 0xff9dbff0),
  (name: 'disgust', words: ['bored', 'disgusted', 'loathing'], color: 0xffc9aee6),
  (name: 'anger', words: ['annoyed', 'angry', 'furious'], color: 0xfff7a39e),
  (name: 'anticipation', words: ['interested', 'expectant', 'vigilant'], color: 0xffffc48a),
];

/// The emotion for [word], or null when it is not in the vocabulary.
Emotion? emotionOf(String? word) {
  final w = word?.toLowerCase();
  for (final e in emotions) {
    if (e.word == w) return e;
  }
  return null;
}

/// The feelings a mood holds, as several can be logged at once and are kept as `joyful, trusting`.
List<String> feelingsOf(String? mood) => [
  for (final f in (mood ?? '').split(','))
    if (f.trim().isNotEmpty) f.trim(),
];

/// A mood as it reads in a sentence, like `joyful, trusting and surprised`.
String moodName(String mood) {
  final all = feelingsOf(mood);
  return all.length < 2 ? mood : '${all.take(all.length - 1).join(', ')} and ${all.last}';
}
