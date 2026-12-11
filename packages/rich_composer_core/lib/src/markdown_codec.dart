import 'dart:convert';

import 'codec.dart';
import 'entity.dart';
import 'registry.dart';
import 'rich_value.dart';
import 'standard_types.dart';

/// Converts a [RichValue] to and from chat-flavoured Markdown.
///
/// | Type | Syntax |
/// | --- | --- |
/// | bold | `**text**` (also reads `__text__`) |
/// | italic | `_text_` (also reads `*text*`) |
/// | underline | `<u>text</u>`, or `__text__` with [underscoreUnderline] |
/// | strike | `~~text~~` |
/// | spoiler | `||text||` |
/// | code | `` `text` ``; a style on it goes outside: ``**`text`**`` |
/// | link | `[text](url)` |
/// | quote | `> ` before each line |
/// | codeBlock | a fenced block with an optional language |
///
/// A line break is a line break; there are no paragraphs, headings or lists.
/// Characters that would read as syntax are escaped with a backslash,
/// except in a web address that stands between spaces or line edges, such
/// as `https://example.com/a_b`. That is written as typed, as renderers
/// that link bare addresses expect, and read back as typed.
///
/// Markdown is not lossless. Whitespace at the edges of a styled range is
/// left unstyled, because `** bold **` is not emphasis. Tokens and app types
/// are written as their plain text, unless [entityLinks] is on, which writes
/// them as `[@Ann](entity:mention?…)` and reads them back exactly.
///
/// [tokenLinks] write chosen token types as links with an address of the
/// app's own instead, such as `[@Ann](acme-user:42)`, for a renderer or a
/// server that already understands that form:
///
/// ```dart
/// const MarkdownCodec(tokenLinks: [
///   MarkdownTokenLink(typeId: TypeIds.mention, scheme: 'acme-user:'),
/// ]);
/// ```
///
/// ```dart
/// const codec = MarkdownCodec();
/// codec.encode(RichValue('Hi Ann', [Entity('bold', 0, 2)])); // **Hi** Ann
/// codec.decode('a _b_').entities; // [Entity(italic, 2..3)]
/// ```
class MarkdownCodec extends RichCodec<String> {
  /// Creates the codec.
  const MarkdownCodec({
    this.underscoreUnderline = false,
    this.entityLinks = false,
    this.tokenLinks = const [],
    this.registry,
  });

  /// Whether `__text__` means underline. When false it means bold, as in
  /// CommonMark, and underline is written as `<u>text</u>`.
  final bool underscoreUnderline;

  /// Whether tokens and types without Markdown syntax are written as links
  /// with an `entity:` address, so that they survive a round trip.
  final bool entityLinks;

  /// Token types written as links with an address of the app's own. They
  /// take precedence over [entityLinks] for their types.
  final List<MarkdownTokenLink> tokenLinks;

  MarkdownTokenLink? _tokenLinkFor(String typeId) {
    for (final link in tokenLinks) {
      if (link.typeId == typeId) return link;
    }
    return null;
  }

  MarkdownTokenLink? _tokenLinkAt(String url) {
    for (final link in tokenLinks) {
      if (url.startsWith(link.scheme)) return link;
    }
    return null;
  }

  /// Tells tokens and blocks apart when encoding. Defaults to the standard
  /// types.
  final EntityRegistry? registry;

  /// The address scheme used by [entityLinks].
  static const String entityScheme = 'entity:';

  static final EntityRegistry _standard = StandardTypes.registry();

  @override
  String get id => 'markdown';

  // ---- encode ----

  static const Map<String, int> _ranks = {
    TypeIds.link: 0,
    TypeIds.bold: 3,
    TypeIds.underline: 4,
    TypeIds.strike: 5,
    TypeIds.spoiler: 6,
    TypeIds.italic: 7,
    TypeIds.code: 9,
  };

  @override
  String encode(RichValue value) {
    final types = registry ?? _standard;
    final text = value.text;
    final inline = <Entity>[];
    final blocks = <Entity>[];
    for (final e in value.entities) {
      if (e.start >= e.end || e.end > text.length) continue;
      if (e.type == TypeIds.quote || e.type == TypeIds.codeBlock) {
        blocks.add(e);
      } else if (types.typeOf(e.type).kind == EntityKind.block) {
        continue;
      } else if (_tokenLinkFor(e.type) case final link?) {
        // Without an id there is nothing to link to: the text stays plain.
        if (e.data[link.idKey] != null) inline.add(e);
      } else if (_ranks.containsKey(e.type) || entityLinks) {
        if (e.type == TypeIds.link && e.data[EntityKeys.href] is! String) {
          continue;
        }
        inline.add(e);
      }
    }

    final out = StringBuffer();
    var lineStart = 0;
    Entity? openCode;
    var fence = '';
    var first = true;
    while (true) {
      var lineEnd = text.indexOf('\n', lineStart);
      if (lineEnd < 0) lineEnd = text.length;
      Entity? block;
      for (final b in blocks) {
        if (b.start <= lineStart && b.end >= lineEnd) {
          block = b;
          break;
        }
      }
      if (!identical(openCode, block) && openCode != null) {
        out.write('\n$fence');
        openCode = null;
      }
      if (!first) out.write('\n');
      first = false;
      final line = text.substring(lineStart, lineEnd);
      if (block != null && block.type == TypeIds.codeBlock) {
        if (openCode == null) {
          openCode = block;
          fence = _fenceFor(text.substring(block.start, block.end));
          final language = block.data[EntityKeys.language];
          out.write(fence);
          if (language is String) out.write(language.replaceAll('\n', ' '));
          out.write('\n');
        }
        out.write(line);
      } else {
        if (block != null) out.write(line.isEmpty ? '>' : '> ');
        out.write(_encodeLine(text, lineStart, lineEnd, inline, types));
      }
      if (lineEnd >= text.length) break;
      lineStart = lineEnd + 1;
    }
    if (openCode != null) out.write('\n$fence');
    return out.toString();
  }

  static String _fenceFor(String content) {
    var longest = 2;
    for (final m in RegExp(r'^`+', multiLine: true).allMatches(content)) {
      if (m.end - m.start > longest) longest = m.end - m.start;
    }
    return '`' * (longest + 1);
  }

  int _rank(Entity e, EntityRegistry types) =>
      _ranks[e.type] ?? (types.typeOf(e.type).kind == EntityKind.token ? 8 : 1);

  String _encodeLine(
    String text,
    int lineStart,
    int lineEnd,
    List<Entity> inline,
    EntityRegistry types,
  ) {
    if (lineStart == lineEnd) return '';
    final here = [
      for (final e in inline)
        if (e.start < lineEnd && e.end > lineStart) e,
    ];
    if (here.isEmpty) {
      return _escape(
        text.substring(lineStart, lineEnd),
        true,
        atLineEnd: true,
      );
    }

    // Cut the line where an entity starts or ends and where whitespace
    // starts or ends, so no delimiter is ever written next to a space.
    final cuts = <int>{lineStart, lineEnd};
    for (final e in here) {
      if (e.start > lineStart) cuts.add(e.start);
      if (e.end < lineEnd) cuts.add(e.end);
    }
    for (var i = lineStart + 1; i < lineEnd; i++) {
      if (_isSpace(text.codeUnitAt(i)) != _isSpace(text.codeUnitAt(i - 1))) {
        cuts.add(i);
      }
    }
    final offsets = cuts.toList()..sort();
    final count = offsets.length - 1;
    List<Entity> activeAt(int i) => [
          for (final e in here)
            if (e.start <= offsets[i] && e.end >= offsets[i + 1]) e,
        ];
    bool blank(int i) => _isSpace(text.codeUnitAt(offsets[i]));

    final tokens = <_Out>[];
    final open = <_Out>[];
    void popTo(int depth) {
      while (open.length > depth) {
        final opener = open.removeLast();
        tokens.add(_Out.close(opener));
      }
    }

    bool isOpen(Entity e) => open.any((o) => identical(o.entity, e));

    // How much of the open stack stays open for a piece with these entities.
    // Nothing can be written inside a code span, and bold or underline never
    // open inside italic: `_a **b**_` would put a double delimiter where a
    // parser could read it as closing the single one. Code and italic are
    // closed and reopened inside instead.
    int surviving(List<Entity> active) {
      var keep = 0;
      while (keep < open.length &&
          active.any((e) => identical(e, open[keep].entity))) {
        keep++;
      }
      var opensAny = false;
      var opensEmphasis = false;
      for (final e in active) {
        if (open.take(keep).any((o) => identical(o.entity, e))) continue;
        opensAny = true;
        if (e.type == TypeIds.bold || e.type == TypeIds.underline) {
          opensEmphasis = true;
        }
      }
      if (!opensAny) return keep;
      for (var k = 0; k < keep; k++) {
        final type = open[k].entity!.type;
        if (type == TypeIds.code || (opensEmphasis && type == TypeIds.italic)) {
          return k;
        }
      }
      return keep;
    }

    for (var i = 0; i < count; i++) {
      if (blank(i)) {
        // Whitespace only keeps open what the next word keeps open, so a
        // delimiter is never written after a space.
        var next = i + 1;
        while (next < count && blank(next)) {
          next++;
        }
        popTo(next < count ? surviving(activeAt(next)) : 0);
      } else {
        final wanted = activeAt(i);
        popTo(surviving(wanted));
        final toOpen = [
          for (final e in wanted)
            if (!isOpen(e)) e,
        ]..sort((a, b) {
            final c = _rank(a, types).compareTo(_rank(b, types));
            return c != 0 ? c : Entity.compare(a, b);
          });
        for (final e in toOpen) {
          final opener = _Out.open(e);
          tokens.add(opener);
          open.add(opener);
        }
      }
      final piece = text.substring(offsets[i], offsets[i + 1]);
      final raw = open.isNotEmpty && open.last.entity!.type == TypeIds.code;
      if (tokens.isNotEmpty && tokens.last.kind == _OutKind.text) {
        tokens.last.text += piece;
      } else {
        tokens.add(_Out.text(piece, raw: raw));
      }
    }
    popTo(0);
    return _render(tokens);
  }

  String _render(List<_Out> tokens) {
    // Italic uses `_`, except inside a word, where only `*` is emphasis.
    bool wordBefore(int i) =>
        i > 0 &&
        tokens[i - 1].kind == _OutKind.text &&
        _isWord(tokens[i - 1].text, tokens[i - 1].text.length - 1);
    bool wordAfter(int i) =>
        i + 1 < tokens.length &&
        tokens[i + 1].kind == _OutKind.text &&
        _isWord(tokens[i + 1].text, 0);
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (t.kind == _OutKind.text || t.entity!.type != TypeIds.italic) continue;
      if (wordBefore(i) && wordAfter(i)) {
        (t.kind == _OutKind.open ? t : t.opener!).star = true;
      }
    }

    final out = StringBuffer();
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final e = t.entity;
      switch (t.kind) {
        case _OutKind.text:
          if (!t.raw) {
            out.write(
              _escape(t.text, i == 0, atLineEnd: i == tokens.length - 1),
            );
          } else {
            out.write(_codeSpan(t.text));
          }
        case _OutKind.open:
          out.write(switch (e!.type) {
            TypeIds.code => '',
            TypeIds.bold => '**',
            TypeIds.italic => t.star ? '*' : '_',
            TypeIds.underline => underscoreUnderline ? '__' : '<u>',
            TypeIds.strike => '~~',
            TypeIds.spoiler => '||',
            _ => '[',
          });
        case _OutKind.close:
          out.write(switch (e!.type) {
            TypeIds.code => '',
            TypeIds.bold => '**',
            TypeIds.italic => t.opener!.star ? '*' : '_',
            TypeIds.underline => underscoreUnderline ? '__' : '</u>',
            TypeIds.strike => '~~',
            TypeIds.spoiler => '||',
            TypeIds.link =>
              '](${_destination(e.data[EntityKeys.href]! as String)})',
            _ => '](${_destination(_addressOf(e))})',
          });
      }
    }
    return out.toString();
  }

  String _addressOf(Entity e) {
    final link = _tokenLinkFor(e.type);
    if (link == null) return _entityAddress(e);
    // Parentheses are escaped too, so the address never needs `<…>`.
    final id = Uri.encodeComponent('${e.data[link.idKey]}')
        .replaceAll('(', '%28')
        .replaceAll(')', '%29');
    return '${link.scheme}$id';
  }

  static String _entityAddress(Entity e) {
    final type = Uri.encodeComponent(e.type);
    if (e.data.isEmpty) return '$entityScheme$type';
    return '$entityScheme$type?${Uri.encodeComponent(jsonEncode(e.data))}';
  }

  static String _destination(String url) {
    url = url.replaceAll('\n', '%0A');
    if (url.isNotEmpty && !RegExp(r'[\s()<>\\]').hasMatch(url)) return url;
    final escaped = url.replaceAllMapped(
      RegExp(r'[<>\\]'),
      (m) => '\\${m.group(0)}',
    );
    return '<$escaped>';
  }

  static String _codeSpan(String content) {
    var longest = 0;
    for (final m in RegExp('`+').allMatches(content)) {
      if (m.end - m.start > longest) longest = m.end - m.start;
    }
    final ticks = '`' * (longest + 1);
    final pad = content.startsWith('`') ||
        content.endsWith('`') ||
        (content.startsWith(' ') &&
            content.endsWith(' ') &&
            content.trim().isNotEmpty);
    return pad ? '$ticks $content $ticks' : '$ticks$content$ticks';
  }

  static const String _special = r'\*_~`|[]<';

  /// A web address that a renderer links as it stands. It holds no
  /// character that could end it early or open other syntax, so it can be
  /// written without escapes.
  static final RegExp _bareUrl = RegExp(
    r'''(?:https?://|www\.)[^\s<>"'`\[\]|\\]+''',
    caseSensitive: false,
  );

  /// The bare address at [i] in [s], if one starts there and stands alone:
  /// whitespace or a line edge on both sides, and no `*`, `_` or `~` last. [atLineStart] and [atLineEnd]
  /// say whether the ends of [s] are line edges.
  static Match? _bareUrlAt(
    String s,
    int i, {
    required bool atLineStart,
    required bool atLineEnd,
  }) {
    final before = i == 0 ? atLineStart : _isSpace(s.codeUnitAt(i - 1));
    if (!before) return null;
    final m = _bareUrl.matchAsPrefix(s, i);
    if (m == null) return null;
    // A delimiter at the end may close a style around the address.
    if ('*_~'.contains(s[m.end - 1])) return null;
    final after = m.end == s.length ? atLineEnd : _isSpace(s.codeUnitAt(m.end));
    return after ? m : null;
  }

  String _escape(String s, bool atLineStart, {bool atLineEnd = false}) {
    final out = StringBuffer();
    var i = 0;
    while (i < s.length) {
      final url = _bareUrlAt(
        s,
        i,
        atLineStart: atLineStart,
        atLineEnd: atLineEnd,
      );
      if (url != null) {
        out.write(url[0]);
        i = url.end;
        continue;
      }
      final c = s[i];
      if (_special.contains(c) || (i == 0 && atLineStart && c == '>')) {
        out.write('\\');
      }
      out.write(c);
      i++;
    }
    return out.toString();
  }

  static bool _isSpace(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0D || c == 0xA0 || c == 0x0C;

  static final RegExp _word = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static bool _isWord(String s, int index) {
    if (index < 0 || index >= s.length) return false;
    var start = index;
    var end = index + 1;
    final c = s.codeUnitAt(index);
    if ((c & 0xFC00) == 0xDC00 && index > 0) start--;
    if ((c & 0xFC00) == 0xD800 && end < s.length) end++;
    return _word.hasMatch(s.substring(start, end));
  }

  // ---- decode ----

  static final RegExp _fenceOpen = RegExp(r'^(`{3,})([^`]*)$');

  @override
  RichValue decode(String input) {
    final lines = input.split('\n');
    final text = StringBuffer();
    final entities = <Entity>[];
    var length = 0;
    var first = true;
    void newLine() {
      if (!first) {
        text.write('\n');
        length++;
      }
      first = false;
    }

    int? quoteStart;
    void endQuote() {
      if (quoteStart != null && length > quoteStart!) {
        entities.add(Entity(TypeIds.quote, quoteStart!, length));
      }
      quoteStart = null;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fence = _fenceOpen.firstMatch(line);
      if (fence != null) {
        final ticks = fence.group(1)!;
        var close = -1;
        for (var j = i + 1; j < lines.length; j++) {
          final l = lines[j].trimRight();
          if (l.length >= ticks.length && l.replaceAll('`', '').isEmpty) {
            close = j;
            break;
          }
        }
        if (close >= 0) {
          endQuote();
          if (close > i + 1) {
            newLine();
            final start = length;
            final body = lines.sublist(i + 1, close).join('\n');
            text.write(body);
            length += body.length;
            final language = fence.group(2)!.trim();
            if (length > start) {
              entities.add(Entity(TypeIds.codeBlock, start, length, {
                if (language.isNotEmpty) EntityKeys.language: language,
              }));
            }
          }
          i = close;
          continue;
        }
      }
      var content = line;
      if (line.startsWith('>')) {
        content = line.substring(line.startsWith('> ') ? 2 : 1);
        newLine();
        quoteStart ??= length;
      } else {
        endQuote();
        newLine();
      }
      final parsed = _Inline(this, content, length, entities).run();
      text.write(parsed);
      length += parsed.length;
    }
    endQuote();
    final result = text.toString();
    return RichValue(result, _join(result, entities));
  }

  /// Joins pieces of one style that the encoder had to split: touching
  /// ranges, and ranges separated only by line breaks.
  List<Entity> _join(String text, List<Entity> entities) {
    final types = registry ?? _standard;
    final sorted = [...entities]..sort(Entity.compare);
    final out = <Entity>[];
    for (final e in sorted) {
      final type = types.typeOf(e.type);
      var merged = false;
      if (type.kind == EntityKind.style && type.mergeAdjacent) {
        for (var i = out.length - 1; i >= 0; i--) {
          final p = out[i];
          if (!p.sameTypeAndData(e) || p.end > e.start) continue;
          final gap = text.substring(p.end, e.start);
          if (gap.isEmpty ||
              (!type.singleLine && gap.replaceAll('\n', '').isEmpty)) {
            out[i] = p.moved(p.start, e.end > p.end ? e.end : p.end);
            merged = true;
          }
          break;
        }
      }
      if (!merged) out.add(e);
    }
    return out;
  }
}

enum _OutKind { text, open, close }

class _Out {
  _Out.text(this.text, {required this.raw})
      : kind = _OutKind.text,
        entity = null,
        opener = null;
  _Out.open(Entity this.entity)
      : kind = _OutKind.open,
        text = '',
        raw = false,
        opener = null;
  _Out.close(_Out this.opener)
      : kind = _OutKind.close,
        text = '',
        raw = false,
        entity = opener.entity;

  final _OutKind kind;
  String text;
  final bool raw;
  final Entity? entity;
  final _Out? opener;

  /// Whether this italic opener is written as `*`.
  bool star = false;
}

class _Tok {
  _Tok.text(this.text)
      : delimiter = null,
        children = null,
        entity = null;
  _Tok.delimiter(String this.delimiter, this.canOpen, this.canClose)
      : text = delimiter,
        children = null,
        entity = null;
  _Tok.span(this.text, Entity this.entity, [this.children]) : delimiter = null;

  final String text;
  final String? delimiter;
  bool canOpen = false;
  bool canClose = false;

  /// For a link, the tokens of its label. For code, null.
  final List<_Tok>? children;

  /// A template entity (type and data) for code spans and links.
  final Entity? entity;

  _Tok? partner;
  bool isOpener = false;

  /// Where an opener sits in the paired token list.
  int position = 0;
}

class _Inline {
  _Inline(this.codec, this.source, this.base, this.entities);

  final MarkdownCodec codec;
  final String source;
  final int base;
  final List<Entity> entities;
  final StringBuffer _out = StringBuffer();

  static final RegExp _punctuation = RegExp(r'''[!-/:-@\[-`{-~]''');

  String run() {
    final tokens = _tokenize(source);
    _emit(tokens);
    return _out.toString();
  }

  List<_Tok> _tokenize(String s) {
    final tokens = <_Tok>[];
    final plain = StringBuffer();
    void flush() {
      if (plain.isEmpty) return;
      tokens.add(_Tok.text(plain.toString()));
      plain.clear();
    }

    bool spaceAt(int i) =>
        i < 0 || i >= s.length || MarkdownCodec._isSpace(s.codeUnitAt(i));

    var i = 0;
    while (i < s.length) {
      final url = MarkdownCodec._bareUrlAt(
        s,
        i,
        atLineStart: true,
        atLineEnd: true,
      );
      if (url != null) {
        plain.write(url[0]);
        i = url.end;
        continue;
      }
      final c = s[i];
      if (c == '\\' && i + 1 < s.length && _punctuation.hasMatch(s[i + 1])) {
        plain.write(s[i + 1]);
        i += 2;
        continue;
      }
      if (c == '`') {
        var n = 1;
        while (i + n < s.length && s[i + n] == '`') {
          n++;
        }
        final close = _closingTicks(s, i + n, n);
        if (close < 0) {
          plain.write(s.substring(i, i + n));
          i += n;
          continue;
        }
        var body = s.substring(i + n, close);
        if (body.length >= 2 &&
            body.startsWith(' ') &&
            body.endsWith(' ') &&
            body.trim().isNotEmpty) {
          body = body.substring(1, body.length - 1);
        }
        flush();
        tokens.add(_Tok.span(body, Entity(TypeIds.code, 0, 0)));
        i = close + n;
        continue;
      }
      if (c == '[') {
        final link = _link(s, i);
        if (link != null) {
          flush();
          tokens.add(link.$1);
          i = link.$2;
          continue;
        }
      }
      if (c == '<' && !codec.underscoreUnderline) {
        if (s.startsWith('<u>', i)) {
          flush();
          tokens.add(_Tok.delimiter('<u>', !spaceAt(i + 3), false));
          i += 3;
          continue;
        }
        if (s.startsWith('</u>', i)) {
          flush();
          tokens.add(_Tok.delimiter('</u>', false, !spaceAt(i - 1)));
          i += 4;
          continue;
        }
      }
      if (c == '*' || c == '_' || c == '~' || c == '|') {
        var n = 1;
        while (i + n < s.length && s[i + n] == c) {
          n++;
        }
        final single = c == '*' || c == '_';
        if (n == 1 && !single) {
          plain.write(c);
          i++;
          continue;
        }
        var canOpen = !spaceAt(i + n);
        var canClose = !spaceAt(i - 1);
        if (c == '_' &&
            MarkdownCodec._isWord(s, i - 1) &&
            MarkdownCodec._isWord(s, i + n) &&
            !(n >= 2 && codec.underscoreUnderline)) {
          canOpen = canClose = false;
        }
        if (!canOpen && !canClose) {
          plain.write(s.substring(i, i + n));
          i += n;
          continue;
        }
        flush();
        tokens.add(_Tok.delimiter(c * n, canOpen, canClose));
        i += n;
        continue;
      }
      plain.write(c);
      i++;
    }
    flush();
    return _pair(tokens);
  }

  static int _closingTicks(String s, int from, int n) {
    var i = from;
    while (i < s.length) {
      if (s[i] != '`') {
        i++;
        continue;
      }
      var m = 1;
      while (i + m < s.length && s[i + m] == '`') {
        m++;
      }
      if (m == n && i > from) return i;
      i += m;
    }
    return -1;
  }

  /// Parses `[label](destination)` at [start]; returns the token and the
  /// offset after it.
  (_Tok, int)? _link(String s, int start) {
    var depth = 0;
    var i = start;
    var labelEnd = -1;
    while (i < s.length) {
      final c = s[i];
      if (c == '\\') {
        i += 2;
        continue;
      }
      if (c == '`') {
        var n = 1;
        while (i + n < s.length && s[i + n] == '`') {
          n++;
        }
        final close = _closingTicks(s, i + n, n);
        i = close < 0 ? i + n : close + n;
        continue;
      }
      if (c == '[') depth++;
      if (c == ']') {
        depth--;
        if (depth == 0) {
          labelEnd = i;
          break;
        }
      }
      i++;
    }
    if (labelEnd < 0 || labelEnd == start + 1) return null;
    if (labelEnd + 1 >= s.length || s[labelEnd + 1] != '(') return null;
    i = labelEnd + 2;
    final url = StringBuffer();
    if (i < s.length && s[i] == '<') {
      i++;
      while (true) {
        if (i >= s.length) return null;
        final c = s[i];
        if (c == '\\' && i + 1 < s.length) {
          url.write(s[i + 1]);
          i += 2;
          continue;
        }
        if (c == '>') break;
        url.write(c);
        i++;
      }
      i++;
    } else {
      var parens = 0;
      while (true) {
        if (i >= s.length) return null;
        final c = s[i];
        if (c == '\\' && i + 1 < s.length && _punctuation.hasMatch(s[i + 1])) {
          url.write(s[i + 1]);
          i += 2;
          continue;
        }
        if (MarkdownCodec._isSpace(s.codeUnitAt(i))) break;
        if (c == '(') parens++;
        if (c == ')') {
          if (parens == 0) break;
          parens--;
        }
        url.write(c);
        i++;
      }
    }
    // An optional title is skipped.
    while (i < s.length && s[i] == ' ') {
      i++;
    }
    if (i < s.length && s[i] == '"') {
      final end = s.indexOf('"', i + 1);
      if (end < 0) return null;
      i = end + 1;
    }
    if (i >= s.length || s[i] != ')') return null;
    final entity = _entityFor(codec, url.toString().replaceAll('%0A', '\n'));
    if (entity == null) return null;
    final children = _tokenize(s.substring(start + 1, labelEnd));
    return (_Tok.span('', entity, children), i + 1);
  }

  static Entity? _entityFor(MarkdownCodec codec, String url) {
    if (url.isEmpty) return null;
    final tokenLink = codec._tokenLinkAt(url);
    if (tokenLink != null) {
      try {
        final id = Uri.decodeComponent(url.substring(tokenLink.scheme.length));
        if (id.isEmpty) return null;
        // The display text is added once the label is known.
        return Entity(tokenLink.typeId, 0, 0, {tokenLink.idKey: id});
      } on ArgumentError {
        return null;
      }
    }
    if (!url.startsWith(MarkdownCodec.entityScheme)) {
      return Entity(TypeIds.link, 0, 0, {EntityKeys.href: url});
    }
    final rest = url.substring(MarkdownCodec.entityScheme.length);
    final q = rest.indexOf('?');
    try {
      final type = Uri.decodeComponent(q < 0 ? rest : rest.substring(0, q));
      if (type.isEmpty) return null;
      if (q < 0) return Entity(type, 0, 0);
      final Object? data =
          jsonDecode(Uri.decodeComponent(rest.substring(q + 1)));
      if (data is! Map) return null;
      return Entity(type, 0, 0, Map<String, Object?>.from(data));
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  /// Splits each run of delimiter characters into delimiters and matches
  /// closers with openers. A run first closes what is open, innermost first,
  /// and opens with what is left. Openers left between a matched pair, and
  /// anything unmatched, stay literal.
  List<_Tok> _pair(List<_Tok> tokens) {
    final out = <_Tok>[];
    final open = <_Tok>[];
    void match(int at, _Tok closer) {
      final opener = open[at];
      open.length = at;
      opener
        ..partner = closer
        ..isOpener = true;
      closer.partner = opener;
      out.add(closer);
    }

    // The index in [out] of the last token that is content. An opener with
    // no content after it cannot be closed: `____` is not empty emphasis.
    var content = -1;
    bool closable(_Tok opener) => content > opener.position;

    void push(String delimiter, [_Tok? token]) {
      final opener = token ?? _Tok.delimiter(delimiter, true, false);
      opener.position = out.length;
      open.add(opener);
      out.add(opener);
    }

    for (final t in tokens) {
      final d = t.delimiter;
      if (d == null) {
        content = out.length;
        out.add(t);
        continue;
      }
      if (d == '<u>') {
        push(d, t);
        continue;
      }
      if (d == '</u>') {
        final at =
            open.lastIndexWhere((o) => o.delimiter == '<u>' && closable(o));
        if (t.canClose && at >= 0) {
          match(at, t);
        } else {
          content = out.length;
          out.add(_Tok.text(d));
        }
        continue;
      }
      final c = d[0];
      final single = c == '*' || c == '_';
      var left = d.length;
      if (t.canClose) {
        while (left > 0) {
          final at = open.lastIndexWhere(
            (o) =>
                o.delimiter![0] == c &&
                o.delimiter!.length <= left &&
                closable(o),
          );
          if (at < 0) break;
          left -= open[at].delimiter!.length;
          match(at, _Tok.delimiter(open[at].delimiter!, false, true));
        }
      }
      if (left > 0 && !t.canOpen) {
        content = out.length;
        out.add(_Tok.text(c * left));
        continue;
      }
      for (; left >= 2; left -= 2) {
        push(c + c);
      }
      if (left == 1) {
        if (single) {
          push(c);
        } else {
          content = out.length;
          out.add(_Tok.text(c));
        }
      }
    }
    return out;
  }

  String _typeOf(String delimiter) => switch (delimiter) {
        '**' => TypeIds.bold,
        '__' => codec.underscoreUnderline ? TypeIds.underline : TypeIds.bold,
        '<u>' => TypeIds.underline,
        '~~' => TypeIds.strike,
        '||' => TypeIds.spoiler,
        _ => TypeIds.italic,
      };

  void _emit(List<_Tok> tokens) {
    final starts = <_Tok, int>{};
    for (final t in tokens) {
      final at = base + _out.length;
      if (t.delimiter != null) {
        if (t.partner == null) {
          _out.write(t.text);
        } else if (t.isOpener) {
          starts[t] = at;
        } else {
          final start = starts[t.partner]!;
          if (at > start) {
            entities.add(Entity(_typeOf(t.partner!.delimiter!), start, at));
          }
        }
      } else if (t.entity != null) {
        if (t.children != null) {
          _emit(t.children!);
        } else {
          _out.write(t.text);
        }
        final end = base + _out.length;
        if (end > at) {
          var data = t.entity!.data;
          if (codec._tokenLinkFor(t.entity!.type) != null) {
            data = {
              ...data,
              EntityKeys.display: _out.toString().substring(at - base),
            };
          }
          entities.add(Entity(t.entity!.type, at, end, data));
        }
      } else {
        _out.write(t.text);
      }
    }
  }
}

/// Writes the tokens of one type as Markdown links with an address of the
/// app's own, and reads such links back as tokens. Used by
/// [MarkdownCodec.tokenLinks].
///
/// A token of [typeId] is written as `[display](scheme + id)`, where the id
/// is `data[idKey]`, URL-encoded. A link whose address starts with [scheme]
/// is read as a token of [typeId] whose data holds the id under [idKey] and
/// the label as its display text.
///
/// ```dart
/// // [@Ann](acme-user:42) <-> Entity('mention', …, {'id': '42', 'display': '@Ann'})
/// const MarkdownTokenLink(typeId: TypeIds.mention, scheme: 'acme-user:');
/// ```
class MarkdownTokenLink {
  /// Links tokens of [typeId] with addresses starting with [scheme].
  const MarkdownTokenLink({
    required this.typeId,
    required this.scheme,
    this.idKey = EntityKeys.id,
  }) : assert(scheme != '');

  /// The token type.
  final String typeId;

  /// The start of the address, including its colon, such as `acme-user:`.
  final String scheme;

  /// The key of the id in the entity data. Read back as a string.
  final String idKey;
}
