import 'package:characters/characters.dart';

const int _lf = 0x0A;

/// The offset of the start of the line containing [offset].
int lineStartOf(String text, int offset) =>
    offset <= 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

/// The offset of the end of the line containing [offset], before its line
/// break.
int lineEndOf(String text, int offset) {
  final i = text.indexOf('\n', offset);
  return i < 0 ? text.length : i;
}

/// Whether [offset] is the first offset of a line.
bool isLineStart(String text, int offset) =>
    offset == 0 || text.codeUnitAt(offset - 1) == _lf;

/// Whether [offset] is the last offset of a line.
bool isLineEnd(String text, int offset) =>
    offset == text.length || text.codeUnitAt(offset) == _lf;

/// Whether [offset] lies between two grapheme clusters of [text], so that a
/// caret or an entity boundary may be placed there.
///
/// The one exception is CR LF, which counts as two units.
bool isGraphemeBoundary(String text, int offset) =>
    graphemeBoundaryBefore(text, offset) == offset;

/// The nearest grapheme boundary at or before [offset].
int graphemeBoundaryBefore(String text, int offset) {
  if (offset <= 0) return 0;
  if (offset >= text.length) return text.length;
  if (_plainPair(text, offset)) return offset;
  final range = _rangeAt(text, offset);
  if (range != null) return range.stringBeforeLength;
  return _splitsSurrogates(text, offset) ? offset - 1 : offset;
}

/// The nearest grapheme boundary at or after [offset].
int graphemeBoundaryAfter(String text, int offset) {
  if (offset <= 0) return 0;
  if (offset >= text.length) return text.length;
  if (_plainPair(text, offset)) return offset;
  final range = _rangeAt(text, offset);
  if (range != null) return text.length - range.stringAfterLength;
  return _splitsSurrogates(text, offset) ? offset + 1 : offset;
}

/// The cluster lookup of `package:characters` throws on some malformed
/// UTF-16 (a string that begins with an unpaired low surrogate). Such text
/// can reach a server, so fall back to surrogate-pair checks instead.
CharacterRange? _rangeAt(String text, int offset) {
  try {
    return CharacterRange.at(text, offset);
  } on RangeError {
    return null;
  }
}

bool _splitsSurrogates(String text, int offset) =>
    (text.codeUnitAt(offset - 1) & 0xFC00) == 0xD800 &&
    (text.codeUnitAt(offset) & 0xFC00) == 0xDC00;

/// Fast path: two code units below the combining range always have a
/// boundary between them.
///
/// CR LF is deliberately treated as two units here although it is one
/// grapheme cluster: lines are delimited by LF alone, and a block must be
/// able to end right before it.
bool _plainPair(String text, int offset) =>
    text.codeUnitAt(offset - 1) < 0x300 && text.codeUnitAt(offset) < 0x300;

/// Snaps `[start, end)` to whole lines, or returns null when no line is
/// covered.
///
/// A block starts at a line start and ends at a line end. A boundary that sits
/// just outside a line break is pulled back to it instead of swallowing the
/// neighbouring line.
(int, int)? snapToLines(String text, int start, int end) {
  final length = text.length;
  if (start < 0) start = 0;
  if (end > length) end = length;
  if (start >= end) return null;
  if (!isLineStart(text, start)) {
    start =
        text.codeUnitAt(start) == _lf ? start + 1 : lineStartOf(text, start);
  }
  if (!isLineEnd(text, end)) {
    end = text.codeUnitAt(end - 1) == _lf ? end - 1 : lineEndOf(text, end);
  }
  return start < end ? (start, end) : null;
}
