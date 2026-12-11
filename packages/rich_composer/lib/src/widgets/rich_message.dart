import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:rich_composer_core/rich_composer_core.dart';

import '../span_builder.dart';
import '../theme.dart';
import 'decoration_painting.dart';

/// Shows a [RichValue] read-only, drawn the way the composer draws it:
/// styled text plus the painted backgrounds, the quote bar and the block
/// panels.
///
/// Use it for sent messages. [stylers] says how each type is drawn; pass the
/// registry of the controller that composed the value, or build one from
/// the same features:
///
/// ```dart
/// final registry = ComposerRegistry([
///   ...ComposerFeature.defaults,
///   const QuoteFeature(),
///   const CodeBlockFeature(),
/// ]);
///
/// RichMessage(value: message, stylers: registry);
/// ```
///
/// Block panels and the quote bar are drawn inside [padding], beside the
/// text, so give the widget its horizontal padding here rather than around
/// it. Colours come from [RichComposerTheme].
class RichMessage extends StatefulWidget {
  /// Creates a view of [value].
  const RichMessage({
    super.key,
    required this.value,
    required this.stylers,
    this.style,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.textScaler,
  });

  /// The text and entities to show.
  final RichValue value;

  /// How each entity type is drawn. Entities of types it does not know are
  /// shown as plain text.
  final StylerLookup stylers;

  /// Base text style. Defaults to the ambient [DefaultTextStyle].
  final TextStyle? style;

  /// Space around the text. Block panels and the quote bar extend into its
  /// horizontal part.
  final EdgeInsetsGeometry padding;

  /// How the text is aligned.
  final TextAlign? textAlign;

  /// The most lines shown, or null for all of them.
  final int? maxLines;

  /// What happens to text that does not fit.
  final TextOverflow? overflow;

  /// How the font is scaled. Defaults to the ambient [MediaQuery].
  final TextScaler? textScaler;

  @override
  State<RichMessage> createState() => _RichMessageState();
}

class _RichMessageState extends State<RichMessage> {
  final GlobalKey _textKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final theme = RichComposerTheme.of(context);
    return CustomPaint(
      painter: _MessagePainter(
        value: widget.value,
        stylers: widget.stylers,
        theme: theme,
        direction: Directionality.of(context),
        textKey: _textKey,
      ),
      child: Padding(
        padding: widget.padding,
        child: Text.rich(
          buildRichSpan(
            value: widget.value,
            stylers: widget.stylers,
            theme: theme,
            style: widget.style,
            decorationFallback: false,
          ),
          key: _textKey,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          textScaler: widget.textScaler,
        ),
      ),
    );
  }
}

class _MessagePainter extends CustomPainter {
  _MessagePainter({
    required this.value,
    required this.stylers,
    required this.theme,
    required this.direction,
    required this.textKey,
  });

  final RichValue value;
  final StylerLookup stylers;
  final RichComposerTheme theme;
  final TextDirection direction;
  final GlobalKey textKey;

  static RenderParagraph? _paragraphOf(Element element) {
    final render = element.renderObject;
    if (render is RenderParagraph) return render;
    RenderParagraph? found;
    element.visitChildren((child) => found ??= _paragraphOf(child));
    return found;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (value.entities.isEmpty) return;
    final context = textKey.currentContext;
    if (context == null) return;
    final paragraph = _paragraphOf(context as Element);
    if (paragraph == null || !paragraph.hasSize) return;
    RenderObject? layer = paragraph.parent;
    while (layer != null &&
        !(layer is RenderCustomPaint && identical(layer.painter, this))) {
      layer = layer.parent;
    }
    if (layer == null) return;
    // The text sits inside this painter's box, offset by the padding.
    final origin = MatrixUtils.transformPoint(
      paragraph.getTransformTo(layer),
      Offset.zero,
    );
    final length = paragraph.text.toPlainText().length;
    paintEntityDecorations(
      canvas,
      value: value,
      stylers: stylers,
      theme: theme,
      direction: direction,
      area: origin & paragraph.size,
      bounds: size,
      boxesFor: (start, end) => end > length
          ? const []
          : paragraph.getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: end),
            ),
      lineAt: (offset) {
        final position = TextPosition(offset: offset);
        final top = paragraph.getOffsetForCaret(position, Rect.zero).dy;
        return (top, top + paragraph.getFullHeightForCaret(position));
      },
    );
  }

  @override
  bool shouldRepaint(_MessagePainter oldDelegate) =>
      oldDelegate.value != value ||
      !identical(oldDelegate.stylers, stylers) ||
      oldDelegate.theme != theme ||
      oldDelegate.direction != direction;
}
