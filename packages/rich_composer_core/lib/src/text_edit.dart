/// One text change: replace `[start, end)` with [replacement].
///
/// ```dart
/// const TextEdit(0, 5, 'Howdy').applyTo('Hello world'); // Howdy world
/// ```
class TextEdit {
  /// Replaces `[start, end)` with [replacement].
  const TextEdit(this.start, this.end, this.replacement)
      : assert(start >= 0 && end >= start);

  /// Inserts [text] at [offset].
  const TextEdit.insert(int offset, String text) : this(offset, offset, text);

  /// Deletes `[start, end)`.
  const TextEdit.delete(int start, int end) : this(start, end, '');

  /// Start of the replaced range in the old text.
  final int start;

  /// End of the replaced range in the old text, exclusive.
  final int end;

  /// The text that takes the place of the range.
  final String replacement;

  /// Change in text length.
  int get delta => replacement.length - (end - start);

  /// Whether nothing is removed.
  bool get isInsertion => start == end;

  /// Whether the edit changes nothing.
  bool get isNoop => start == end && replacement.isEmpty;

  /// Applies the edit to [text].
  String applyTo(String text) => text.replaceRange(start, end, replacement);

  /// Derives the single edit that turns [oldText] into [newText], or null
  /// when they are equal.
  ///
  /// [caret] is the collapsed caret offset in [newText] after the change.
  /// When given, the edit is placed so that it ends at the caret, which makes
  /// typing or deleting one of several repeated characters land where the
  /// user actually typed.
  ///
  /// ```dart
  /// TextEdit.diff('aaa', 'aaaa', caret: 2); // insert 'a' at 1
  /// ```
  static TextEdit? diff(String oldText, String newText, {int? caret}) {
    if (oldText == newText) return null;
    final oldLen = oldText.length;
    final newLen = newText.length;
    final shorter = oldLen < newLen ? oldLen : newLen;

    var suffix = 0;
    if (caret != null && caret >= 0 && caret <= newLen) {
      final tail = newLen - caret;
      if (tail <= oldLen &&
          _regionEquals(oldText, oldLen - tail, newText, caret, tail)) {
        suffix = tail;
      }
    }

    var prefix = 0;
    final prefixLimit = shorter - suffix;
    while (prefix < prefixLimit &&
        oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
      prefix++;
    }
    final suffixLimit = shorter - prefix;
    while (suffix < suffixLimit &&
        oldText.codeUnitAt(oldLen - suffix - 1) ==
            newText.codeUnitAt(newLen - suffix - 1)) {
      suffix++;
    }

    // Never cut between the two halves of a surrogate pair.
    if (prefix > 0 && _isHighSurrogate(oldText.codeUnitAt(prefix - 1))) {
      prefix--;
    }
    if (suffix > 0 && _isLowSurrogate(oldText.codeUnitAt(oldLen - suffix))) {
      suffix--;
    }

    return TextEdit(
      prefix,
      oldLen - suffix,
      newText.substring(prefix, newLen - suffix),
    );
  }

  static bool _regionEquals(String a, int ai, String b, int bi, int length) {
    for (var i = 0; i < length; i++) {
      if (a.codeUnitAt(ai + i) != b.codeUnitAt(bi + i)) return false;
    }
    return true;
  }

  static bool _isHighSurrogate(int c) => (c & 0xFC00) == 0xD800;
  static bool _isLowSurrogate(int c) => (c & 0xFC00) == 0xDC00;

  @override
  bool operator ==(Object other) =>
      other is TextEdit &&
      other.start == start &&
      other.end == end &&
      other.replacement == replacement;

  @override
  int get hashCode => Object.hash(start, end, replacement);

  @override
  String toString() => 'TextEdit($start..$end -> "$replacement")';
}
