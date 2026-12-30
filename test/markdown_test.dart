import 'package:beebetter/core/markdown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads inline feelings and the strongest one', () {
    const text = 'Rough morning :anxious 8: then lunch :calm:. Not a feeling: :banana:';
    expect(feelingsIn(text), [('anxious', 8), ('calm', null)]);
    expect(strongestFeeling(text), 'anxious');
    expect(strongestFeeling('No tags here'), isNull);
    expect(strongestFeeling(':sad 3: and :hopeful 3:'), 'hopeful');
  });

  test('plain text keeps the words and drops the syntax', () {
    const text = '# Lake day\n\n**Still** water, see [[Monday walk]].\n\n> [!gratitude]\n> my sister\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nFelt :calm 6: & ok';
    final plain = plainText(text);
    expect(plain, contains('Lake day'));
    expect(plain, contains('Still water, see Monday walk.'));
    expect(plain, contains('my sister'));
    expect(plain, contains('Felt calm & ok'));
    expect(plain, isNot(contains('**')));
    expect(plain, isNot(contains('[!')));
  });
}
