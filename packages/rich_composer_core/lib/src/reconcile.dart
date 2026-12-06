import 'entity.dart';
import 'normalize.dart';
import 'registry.dart';
import 'rich_value.dart';
import 'text_edit.dart';

/// Applies [edit] to the text of [value] and shifts every entity through it.
///
/// This is the heart of the composer: a pure function with no state.
///
/// For an edit that replaces `[s, e)` and an entity `[a, b)`:
///
/// | Position of the edit | Result |
/// | --- | --- |
/// | After the entity | unchanged |
/// | Before the entity | both ends shift by the length change |
/// | Insertion strictly inside | the entity grows; a token is dropped |
/// | Insertion at the end | grows only if the type's edge is inclusive |
/// | Insertion at the start | grows only if the type's edge is inclusive |
/// | Replacement inside the entity | the entity grows or shrinks |
/// | Covers the entity and more | removed |
/// | Overlaps the start or the end | clipped to the surviving part |
///
/// Details:
/// - A token touched anywhere in its interior is dropped; its remaining
///   characters stay as plain text. Call [expandEditForTokens] first to
///   delete the token as a unit instead.
/// - Replacing exactly the whole range keeps the entity only when the type's
///   end edge is inclusive, so an autocorrected bold word stays bold while a
///   retyped link is no longer a link.
/// - A line break inserted into a [EntityType.singleLine] entity splits it
///   around the inserted text instead of growing it.
///
/// The result is normalised, so every invariant of [normalize] holds.
///
/// ```dart
/// final v = RichValue('Hello world', [Entity('bold', 0, 5)]);
/// final r = reconcile(v, const TextEdit.insert(5, '!'), registry);
/// // r.text == 'Hello! world', bold covers 0..6
/// ```
RichValue reconcile(RichValue value, TextEdit edit, EntityRegistry registry) {
  RangeError.checkValidRange(edit.start, edit.end, value.text.length);
  final text = edit.applyTo(value.text);
  final shifted = <Entity>[];
  for (final entity in value.entities) {
    _shift(entity, registry.typeOf(entity.type), edit, shifted);
  }
  return RichValue(text, normalizeEntities(text, shifted, registry));
}

/// Widens [edit] so that it never touches only a part of a token.
///
/// An edit that reaches into a token is expanded to cover the whole token,
/// which makes a backspace at the end of a mention remove the full mention.
TextEdit expandEditForTokens(
  RichValue value,
  TextEdit edit,
  EntityRegistry registry,
) {
  var start = edit.start;
  var end = edit.end;
  for (final entity in value.entities) {
    if (registry.typeOf(entity.type).kind != EntityKind.token) continue;
    final touches = edit.isInsertion
        ? edit.start > entity.start && edit.start < entity.end
        : entity.overlaps(edit.start, edit.end);
    if (!touches) continue;
    if (entity.start < start) start = entity.start;
    if (entity.end > end) end = entity.end;
  }
  if (start == edit.start && end == edit.end) return edit;
  return TextEdit(start, end, edit.replacement);
}

void _shift(Entity entity, EntityType type, TextEdit edit, List<Entity> out) {
  final s = edit.start;
  final e = edit.end;
  final n = edit.replacement.length;
  final d = edit.delta;
  final a = entity.start;
  final b = entity.end;

  void keep(int start, int end) {
    if (end > start) out.add(entity.moved(start, end));
  }

  final isToken = type.kind == EntityKind.token;
  final breaks = type.singleLine && edit.replacement.contains('\n');

  if (s == e) {
    if (n == 0 || s > b) return keep(a, b);
    if (s < a) return keep(a + d, b + d);
    if (s > a && s < b) {
      if (isToken) return;
      if (breaks) {
        keep(a, s);
        return keep(s + n, b + n);
      }
      return keep(a, b + n);
    }
    if (s == b) {
      return type.edges.growsAtEnd && !breaks ? keep(a, b + n) : keep(a, b);
    }
    // s == a
    return type.edges.growsAtStart && !breaks
        ? keep(a, b + n)
        : keep(a + n, b + n);
  }

  if (e <= a) return keep(a + d, b + d);
  if (s >= b) return keep(a, b);
  if (isToken) return;

  if (s >= a && e <= b) {
    if (s == a && e == b && !type.edges.growsAtEnd) return;
    if (breaks) {
      keep(a, s);
      return keep(s + n, b + d);
    }
    return keep(a, b + d);
  }
  if (s <= a && e >= b) return;
  if (s < a) return keep(s + n, b + d);
  // The edit starts inside the entity and runs past its end.
  return type.edges.growsAtEnd && n > 0 && !breaks
      ? keep(a, s + n)
      : keep(a, s);
}
