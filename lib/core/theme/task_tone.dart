import 'package:flutter/material.dart';

/// A task keeps its visual identity across shortcuts, study and agents.
enum TaskTone {
  document(0xFFE6EFFF, 0xFF2453A6, 0xFF192F4B, 0xFFA9CAFF),
  meeting(0xFFF0E9FF, 0xFF6840A4, 0xFF31294D, 0xFFD3BCFF),
  learning(0xFFFFEED6, 0xFF92450D, 0xFF402E23, 0xFFFFC688),
  notes(0xFFDBF6EC, 0xFF00624F, 0xFF103932, 0xFF80E7C8),
  feedback(0xFFFFE7E5, 0xFF9D3844, 0xFF422632, 0xFFFFB7BB);

  const TaskTone(this._paper, this._ink, this._night, this._light);
  final int _paper, _ink, _night, _light;
  Color fill(Brightness b) => Color(b == Brightness.dark ? _night : _paper);
  Color ink(Brightness b) => Color(b == Brightness.dark ? _light : _ink);

  Widget badge(BuildContext context, IconData icon, {bool onTint = false}) {
    final b = Theme.of(context).brightness;
    return CircleAvatar(
      radius: onTint ? 18 : 20,
      backgroundColor: onTint
          ? (b == Brightness.dark ? Colors.black26 : Colors.white)
          : fill(b),
      child: Icon(icon, size: onTint ? 20 : 22, color: ink(b)),
    );
  }
}
