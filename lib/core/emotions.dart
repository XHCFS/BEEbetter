/// A feeling word placed on the two axes of everyday mood (Russell's circumplex)
/// and on the six core feelings of Willcox's feelings wheel.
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
];

/// The emotion for [word], or null when it is not in the vocabulary.
Emotion? emotionOf(String? word) {
  final w = word?.toLowerCase();
  for (final e in emotions) {
    if (e.word == w) return e;
  }
  return null;
}
