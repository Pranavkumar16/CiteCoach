import 'dart:async';

/// Show the first token immediately. Coalesce bursts of subsequent tokens.
/// The caller replaces the preview with the authoritative result on completion.
class TokenBuffer {
  TokenBuffer(this.emit);
  final void Function(String) emit;
  final _pending = StringBuffer();
  Timer? _timer;
  bool _started = false;

  void add(String part) {
    if (part.isEmpty) return;
    _pending.write(part);
    if (!_started) {
      if (part.trim().isEmpty) return;
      _started = true;
      _flush();
    } else {
      _timer ??= Timer(const Duration(milliseconds: 64), _flush);
    }
  }

  void _flush() {
    _timer = null;
    final value = _pending.toString();
    _pending.clear();
    emit(value);
  }

  String get pending => _pending.toString();

  void reset() {
    _timer?.cancel();
    _timer = null;
    _started = false;
    _pending.clear();
  }
}
