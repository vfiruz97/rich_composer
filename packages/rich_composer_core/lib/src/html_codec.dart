import 'dart:convert';

import 'codec.dart';
import 'entity.dart';
import 'normalize.dart';
import 'registry.dart';
import 'rich_value.dart';
import 'standard_types.dart';

/// Converts a [RichValue] to and from HTML.
///
/// | Type | Tag |
/// | --- | --- |
/// | bold, italic, underline, strike, code | `<b> <i> <u> <s> <code>` |
/// | link | `<a href>` |
/// | quote, codeBlock | `<blockquote> <pre>` |
/// | everything else (spoiler, tokens, app types) | `<span data-type>` |
///
/// Entity data that a tag cannot express is stored as JSON in a `data-entity`
/// attribute, so `decode(encode(v)) == v` for every valid value, app-defined
/// types included.
///
/// Line breaks are written as `<br>` and whitespace is significant: render
/// the output with `white-space: pre-wrap`.
///
/// ```dart
/// const codec = HtmlCodec();
/// codec.encode(RichValue('Hi Ann', [Entity('bold', 0, 2)])); // <b>Hi</b> Ann
/// ```
///
/// To read HTML from other sources, such as a web page on the clipboard, use
/// [HtmlCodec.foreign], which collapses whitespace the way a browser does.
class HtmlCodec extends RichCodec<String> {
  /// Creates the codec for HTML produced by this codec.
  ///
  /// [registry] tells blocks and tokens apart so tags nest correctly; it
  /// defaults to the standard types. [tags] maps extra dataless style ids to
  /// tag names, for example `{'acme.highlight': 'mark'}`.
  const HtmlCodec({this.registry, this.tags = const {}})
      : collapseWhitespace = false;

  /// Creates a codec that reads HTML written by other programs: runs of
  /// whitespace collapse to one space and non-breaking spaces become spaces.
  const HtmlCodec.foreign({this.registry, this.tags = const {}})
      : collapseWhitespace = true;

  /// The registry used to order nested tags.
  final EntityRegistry? registry;

  /// Extra type id to tag name mappings for dataless styles.
  final Map<String, String> tags;

  /// Whether decoding treats whitespace as a browser does.
  final bool collapseWhitespace;

  static const Map<String, String> _defaultTags = {
    TypeIds.bold: 'b',
    TypeIds.italic: 'i',
    TypeIds.underline: 'u',
    TypeIds.strike: 's',
    TypeIds.code: 'code',
    TypeIds.link: 'a',
    TypeIds.quote: 'blockquote',
    TypeIds.codeBlock: 'pre',
  };

  static const Map<String, String> _tagTypes = {
    'b': TypeIds.bold,
    'strong': TypeIds.bold,
    'i': TypeIds.italic,
    'em': TypeIds.italic,
    'u': TypeIds.underline,
    'ins': TypeIds.underline,
    's': TypeIds.strike,
    'strike': TypeIds.strike,
    'del': TypeIds.strike,
    'code': TypeIds.code,
    'a': TypeIds.link,
    'blockquote': TypeIds.quote,
    'pre': TypeIds.codeBlock,
  };

  static const Set<String> _blockTags = {
    'p', 'div', 'li', 'ul', 'ol', 'tr', 'table', 'section', 'article', //
    'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'pre',
  };

  static const Set<String> _voidTags = {
    'br',
    'img',
    'hr',
    'input',
    'meta',
    'link',
    'wbr',
    'col',
    'source',
  };

  static const Set<String> _skippedTags = {'script', 'style', 'head', 'title'};

  @override
  String get id => 'html';

  // ---- encode ----

  @override
  String encode(RichValue value) {
    final types = registry ?? _standard;
    final text = value.text;
    final entities = value.entities
        .where((e) => e.start < e.end && e.end <= text.length)
        .toList();
    if (entities.isEmpty) return _escapeText(text, false);

    // Blocks are outermost and tokens innermost, so neither is split by a
    // style that partly overlaps it.
    int rank(Entity e) => switch (types.typeOf(e.type).kind) {
          EntityKind.block => 0,
          EntityKind.style => 1,
          EntityKind.token => 2,
        };
    int nesting(Entity a, Entity b) {
      final c = rank(a).compareTo(rank(b));
      return c != 0 ? c : Entity.compare(a, b);
    }

    final cuts = <int>{0, text.length};
    for (final e in entities) {
      cuts
        ..add(e.start)
        ..add(e.end);
    }
    final offsets = cuts.toList()..sort();

    // First pass: where each tag opens and closes. An entity that had to be
    // closed and reopened to keep the tags nested gets several pieces.
    final ops = <(int, Entity?, String)>[]; // 0 open, 1 close, 2 text
    final pieces = Map<Entity, int>.identity();
    final open = <Entity>[];
    for (var i = 0; i + 1 < offsets.length; i++) {
      final from = offsets[i];
      final to = offsets[i + 1];
      final active = [
        for (final e in entities)
          if (e.start <= from && e.end >= to) e,
      ]..sort(nesting);

      var common = 0;
      while (common < open.length &&
          common < active.length &&
          identical(open[common], active[common])) {
        common++;
      }
      for (var k = open.length - 1; k >= common; k--) {
        ops.add((1, open[k], ''));
      }
      open.length = common;
      for (var k = common; k < active.length; k++) {
        final e = active[k];
        ops.add((0, e, ''));
        pieces[e] = (pieces[e] ?? 0) + 1;
        open.add(e);
      }
      final inPre = open.any((e) => _tagOf(e) == 'pre');
      ops.add((2, null, _escapeText(text.substring(from, to), inPre)));
    }
    for (var k = open.length - 1; k >= 0; k--) {
      ops.add((1, open[k], ''));
    }

    final ids = Map<Entity, int>.identity();
    final out = StringBuffer();
    for (final (kind, e, s) in ops) {
      if (kind == 2) {
        out.write(s);
      } else if (kind == 1) {
        out.write('</${_tagOf(e!)}>');
      } else {
        final split = pieces[e!]! > 1;
        out.write(_openTag(e, piece: split ? ids[e] ??= ids.length : null));
      }
    }
    return out.toString();
  }

  String _tagOf(Entity e) => tags[e.type] ?? _defaultTags[e.type] ?? 'span';

  String _openTag(Entity e, {required int? piece}) {
    final tag = _tagOf(e);
    final out = StringBuffer('<$tag');
    var data = e.data;
    if (tag == 'span') {
      out.write(' data-type="${_escapeAttribute(e.type)}"');
    } else if (tag == 'a') {
      final href = data[EntityKeys.href];
      if (href is String) {
        out.write(' href="${_escapeAttribute(href)}"');
        if (data.length == 1) data = const {};
      }
    }
    if (data.isNotEmpty) {
      out.write(' data-entity="${_escapeAttribute(jsonEncode(data))}"');
    }
    // Names the pieces of an entity that was split to keep tags nested.
    if (piece != null) out.write(' data-c="$piece"');
    out.write('>');
    return out.toString();
  }

  static String _escapeText(String text, bool inPre) {
    final out = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      out.write(switch (c) {
        '&' => '&amp;',
        '<' => '&lt;',
        '>' => '&gt;',
        '\n' => inPre ? '\n' : '<br>',
        _ => c,
      });
    }
    return out.toString();
  }

  static String _escapeAttribute(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  // ---- decode ----

  @override
  RichValue decode(String input) {
    final parser = _HtmlParser(this, input)..run();
    final types = registry;
    return types == null
        ? RichValue(parser.text.toString(), parser.entities)
        : RichValue(
            parser.text.toString(),
            normalizeEntities(parser.text.toString(), parser.entities, types),
          );
  }

  static final EntityRegistry _standard = StandardTypes.registry();
}

class _Open {
  _Open(this.tag, this.type, this.data, this.start, this.piece, this.inBreak);
  final String tag;
  final String? type;
  final Map<String, Object?> data;
  int start;
  final String? piece;
  final bool inBreak;
}

class _HtmlParser {
  _HtmlParser(this.codec, this.html);

  final HtmlCodec codec;
  final String html;

  final StringBuffer text = StringBuffer();
  final List<Entity> entities = [];
  final List<_Open> _stack = [];
  final Map<String, int> _pieces = {};
  int _length = 0;
  bool _endsWithNewline = true;
  bool _endsWithSpace = false;

  /// A block element was closed: the next content starts on a new line.
  bool _needBreak = false;

  bool get _inPre => _stack.any((o) => o.tag == 'pre');

  void run() {
    var i = 0;
    final n = html.length;
    while (i < n) {
      final lt = html.indexOf('<', i);
      if (lt < 0) {
        _text(html.substring(i));
        break;
      }
      if (lt > i) _text(html.substring(i, lt));
      if (html.startsWith('<!--', lt)) {
        final end = html.indexOf('-->', lt + 4);
        i = end < 0 ? n : end + 3;
        continue;
      }
      final gt = _tagEnd(lt);
      if (gt < 0) {
        _text(html.substring(lt));
        break;
      }
      final body = html.substring(lt + 1, gt);
      i = gt + 1;
      if (body.startsWith('!') || body.startsWith('?')) continue;
      if (body.startsWith('/')) {
        _close(body.substring(1).trim().toLowerCase());
        continue;
      }
      final (name, attributes) = _parseTag(body);
      if (name.isEmpty) {
        _text('<$body>');
        continue;
      }
      if (HtmlCodec._skippedTags.contains(name)) {
        final end = html.toLowerCase().indexOf('</$name', i);
        final close = end < 0 ? -1 : html.indexOf('>', end);
        i = close < 0 ? n : close + 1;
        continue;
      }
      _open(name, attributes);
    }
    while (_stack.isNotEmpty) {
      _finish(_stack.removeLast());
    }
  }

  /// The index of the `>` that ends the tag starting at [lt], skipping any
  /// `>` inside a quoted attribute value.
  int _tagEnd(int lt) {
    String? quote;
    for (var i = lt + 1; i < html.length; i++) {
      final c = html[i];
      if (quote != null) {
        if (c == quote) quote = null;
      } else if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '>') {
        return i;
      }
    }
    return -1;
  }

  static final RegExp _name = RegExp(r'^[a-zA-Z][a-zA-Z0-9]*');
  static final RegExp _attribute = RegExp(
    r'''([^\s=/>]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?''',
  );

  (String, Map<String, String>) _parseTag(String body) {
    final match = _name.firstMatch(body);
    if (match == null) return ('', const {});
    final attributes = <String, String>{};
    for (final a in _attribute.allMatches(body, match.end)) {
      final value = a.group(2) ?? a.group(3) ?? a.group(4) ?? '';
      attributes[a.group(1)!.toLowerCase()] = _unescape(value);
    }
    return (match.group(0)!.toLowerCase(), attributes);
  }

  void _append(String s) {
    if (s.isEmpty) return;
    text.write(s);
    _length += s.length;
    _endsWithNewline = s.endsWith('\n');
    _endsWithSpace = s.endsWith(' ');
  }

  /// Starts the new line owed after a closed block, before real content.
  void _breakBeforeContent() {
    if (!_needBreak) return;
    _needBreak = false;
    final at = _length;
    _append('\n');
    // Inline elements opened since the block closed start after the break.
    for (final o in _stack) {
      if (o.inBreak && o.start == at) o.start = at + 1;
    }
  }

  void _text(String raw) {
    var s = _unescape(raw);
    if (codec.collapseWhitespace && !_inPre) {
      s = s.replaceAll(' ', ' ').replaceAll(_whitespace, ' ');
      if (s.startsWith(' ') &&
          (_endsWithNewline || _endsWithSpace || _needBreak)) {
        s = s.substring(1);
      }
    }
    if (s.isEmpty) return;
    _breakBeforeContent();
    _append(s);
  }

  static final RegExp _whitespace = RegExp(r'\s+');

  void _open(String name, Map<String, String> attributes) {
    if (name == 'br') {
      if (_needBreak) {
        // This break is the one the closed block was waiting for.
        _needBreak = false;
        _append('\n');
      } else {
        _append('\n');
      }
      return;
    }
    if (HtmlCodec._voidTags.contains(name)) return;

    final isBlock = HtmlCodec._blockTags.contains(name);
    if (isBlock) {
      _needBreak = false;
      if (_length > 0 && !_endsWithNewline) _append('\n');
    }

    String? type = attributes['data-type'];
    var data = const <String, Object?>{};
    if (type == null) {
      for (final entry in codec.tags.entries) {
        if (entry.value == name) type = entry.key;
      }
      type ??= HtmlCodec._tagTypes[name];
      if (type == TypeIds.code && _inPre) {
        // <pre><code class="language-x">: the pre is the block.
        final language = _language(attributes['class']);
        if (language != null && _stack.isNotEmpty && _stack.last.tag == 'pre') {
          final pre = _stack.removeLast();
          _stack.add(_Open(
              pre.tag,
              pre.type,
              {...pre.data, EntityKeys.language: language},
              pre.start,
              pre.piece,
              pre.inBreak));
        }
        type = null;
      }
      if (type == TypeIds.link) {
        final href = attributes['href'];
        if (href == null || href.isEmpty) {
          type = null;
        } else {
          data = {EntityKeys.href: href};
        }
      }
    }
    final json = attributes['data-entity'];
    if (json != null) {
      try {
        final Object? decoded = jsonDecode(json);
        if (decoded is Map) data = Map<String, Object?>.from(decoded);
      } on FormatException {
        // Keep what the tag itself said.
      }
    }
    _stack.add(_Open(
      name,
      type,
      data,
      _length,
      attributes['data-c'],
      _needBreak,
    ));
  }

  static String? _language(String? classes) {
    if (classes == null) return null;
    for (final c in classes.split(RegExp(r'\s+'))) {
      if (c.startsWith('language-') && c.length > 9) return c.substring(9);
    }
    return null;
  }

  void _close(String name) {
    final index = _stack.lastIndexWhere((o) => o.tag == name);
    if (index < 0) {
      // A stray closing block tag still ends a line, e.g. `</p>` alone.
      if (HtmlCodec._blockTags.contains(name) && _length > 0) {
        _needBreak = true;
      }
      return;
    }
    while (_stack.length > index) {
      _finish(_stack.removeLast());
    }
  }

  void _finish(_Open open) {
    final type = open.type;
    if (type != null && _length > open.start) {
      final entity = Entity(type, open.start, _length, open.data);
      final piece = open.piece;
      final previous = piece == null ? null : _pieces[piece];
      if (previous != null &&
          entities[previous].end == entity.start &&
          entities[previous].sameTypeAndData(entity)) {
        entities[previous] = entities[previous].moved(
          entities[previous].start,
          entity.end,
        );
      } else {
        if (piece != null) _pieces[piece] = entities.length;
        entities.add(entity);
      }
    }
    if (HtmlCodec._blockTags.contains(open.tag) && _length > 0) {
      _needBreak = true;
    }
  }

  static final RegExp _reference = RegExp(r'&(#[xX]?[0-9a-fA-F]+|[a-zA-Z]+);');

  static const Map<String, String> _named = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
  };

  static String _unescape(String s) {
    if (!s.contains('&')) return s;
    return s.replaceAllMapped(_reference, (m) {
      final body = m.group(1)!;
      if (body.startsWith('#')) {
        final hex = body.length > 1 && (body[1] == 'x' || body[1] == 'X');
        final code = int.tryParse(
          body.substring(hex ? 2 : 1),
          radix: hex ? 16 : 10,
        );
        if (code == null || code <= 0 || code > 0x10FFFF) return m.group(0)!;
        return String.fromCharCode(code);
      }
      return _named[body] ?? m.group(0)!;
    });
  }
}
