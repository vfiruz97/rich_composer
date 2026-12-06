/// Pure-Dart model for rich message text: a plain string plus typed entity
/// ranges, the reconciliation that keeps the ranges correct across edits, and
/// codecs. Has no Flutter dependency, so a server can validate or convert
/// messages with the same code the client uses.
library;

export 'src/boundaries.dart';
export 'src/codec.dart';
export 'src/detector.dart';
export 'src/entity.dart';
export 'src/html_codec.dart';
export 'src/input_rule.dart';
export 'src/invariants.dart';
export 'src/markdown_codec.dart';
export 'src/normalize.dart';
export 'src/operations.dart';
export 'src/reconcile.dart';
export 'src/registry.dart';
export 'src/rich_value.dart';
export 'src/standard_types.dart';
export 'src/text_edit.dart';
