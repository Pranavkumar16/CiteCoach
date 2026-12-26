import 'dart:convert';
import '../lib/features/chat/data/chat_window.dart';
import '../lib/features/thinkly/reply_policy.dart';

void main() {
  for (final (q, a, next) in [
    (
      'What is evaporation?',
      'Evaporation is when a liquid turns into a gas. It happens faster when the liquid is warm.',
      'Give an example.'
    ),
    (
      'What is a noun?',
      'A noun names a person, place, thing or idea.',
      'What about a verb?'
    ),
    (
      'How does a compass work?',
      'Its magnetic needle lines up with Earth’s magnetic field.',
      'Does it work underwater?'
    )
  ]) {
    final w = ChatWindow();
    final first = ReplyPolicy.prompt(q, '', '', true);
    final initial = w.prompt(first);
    w.remember(first, a);
    print(jsonEncode([
      q,
      a,
      next,
      initial,
      w.prompt(ReplyPolicy.prompt(next, '', '', true))
    ]));
  }
}
