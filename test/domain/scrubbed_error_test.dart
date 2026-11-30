import 'package:flutter_app_template/src/domain/usage/scrubbed_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps only the type of errors that quote their input', () {
    expect(
      '${const ScrubbedError(FormatException('secret text'))}',
      'FormatException',
    );
    expect('${ScrubbedError(ArgumentError.value('secret'))}', 'ArgumentError');
    expect('${ScrubbedError(RangeError('secret'))}', 'RangeError');
    expect('${const ScrubbedError('secret')}', 'String');
  });

  test('keeps the message of errors that hold no user content', () {
    expect(
      '${ScrubbedError(StateError('No user'))}',
      'StateError: Bad state: No user',
    );
    expect(
      '${ScrubbedError(RangeError.index(5, [1, 2]))}',
      'IndexError: RangeError: Index out of range: '
          'index should be less than 2: 5',
    );
  });
}
