import 'dart:convert';

/// Keep completed turns in their original token order so llama.cpp can
/// retain matching KV entries. Never persist this state or share it across chats.
class ChatWindow {
  static const system =
      '<|im_start|>system\nYou are Thinkly. Answer briefly and accurately. Say when uncertain.<|im_end|>\n';
  static const _assistant =
      '\n/no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n';
  final _turns = <String>[];
  static String _safe(String s) => s.replaceAll(RegExp(r'<+\|'), '');
  static String _turn(String q) => '<|im_start|>user\n${_safe(q)}$_assistant';

  String prompt(String question) {
    final current = _turn(question);
    // UTF-8 bytes conservatively bound the token budget for long inputs.
    while (_turns.isNotEmpty &&
        utf8.encode(_turns.join() + current).length > 1450) {
      _turns.removeAt(0);
    }
    return '$system${_turns.join()}$current';
  }

  void remember(String question, String answer) {
    if (answer.trim().isEmpty) return;
    var turn = '${_turn(question)}${_safe(answer)}<|im_end|>\n';
    if (utf8.encode(turn).length > 800) {
      // Bound long replies even if that means a prefix miss next time.
      turn =
          '${_turn(String.fromCharCodes(question.runes.take(90)))}${_safe(String.fromCharCodes(answer.runes.take(140)))}<|im_end|>\n';
    }
    _turns.add(turn);
    while (_turns.length > 1 &&
        (_turns.length > 3 || utf8.encode(_turns.join()).length > 800)) {
      _turns.removeAt(0);
    }
  }

  void clear() => _turns.clear();
}
