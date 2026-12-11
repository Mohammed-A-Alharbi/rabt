/// Turns an edit of the phone's text field into what must be typed on the
/// computer: a number of backspaces followed by new text.
///
/// Live typing works by diffing the field before and after each change,
/// so autocorrect, swipe typing and IME composition all just work.
({int backspaces, String insert}) diffText(String before, String after) {
  final a = before.runes.toList();
  final b = after.runes.toList();
  var common = 0;
  while (common < a.length && common < b.length && a[common] == b[common]) {
    common++;
  }
  return (backspaces: a.length - common, insert: String.fromCharCodes(b.sublist(common)));
}
