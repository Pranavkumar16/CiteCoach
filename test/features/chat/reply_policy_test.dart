import 'package:citecoach/features/thinkly/reply_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quick answers respect longer requests and the user switch', () {
    expect(ReplyPolicy.quick('What is a noun?', true), isTrue);
    expect(ReplyPolicy.quick('What is a noun?', false), isFalse);
    for (final q in ['Explain step by step', 'Detailed plan', 'Write code']) {
      expect(ReplyPolicy.quick(q, true), isFalse);
    }
  });
  test('reply preference is optional and separate from the question', () {
    expect(ReplyPolicy.prompt('Why?', '', '', false), 'Question: Why?');
    final prompt = ReplyPolicy.prompt('Why?', 'You: Hello', 'Simple English', true);
    expect(prompt, contains('Preferred style: Simple English'));
    expect(prompt, endsWith('You: Hello\nQuestion: Why?'));
  });
}
