## Unreleased

## 0.2.0

- `MarkdownCodec.tokenLinks` writes chosen token types as links with an
  address of the app's own, such as `[@Ann](acme-user:42)`, and reads them
  back as tokens (`MarkdownTokenLink`).

- **Breaking:** `StandardTypes.code` excludes only `link`. It
  overlaps bold, italic, underline, strike and spoiler. A peer on 0.1.1 or
  older drops one of two such overlapping entities when it normalises.
- `EntityType.literal`: a `DelimiterRule` does not fire when one of its
  delimiters lies inside a literal range. `StandardTypes.code` is literal.
- **Breaking:** `MarkdownCodec` writes a style on inline code outside the
  code span (`**`code`**`), where it used to drop the style.

## 0.1.1

No changes; released with rich_composer 0.1.1.

## 0.1.0

Initial release.

- `RichValue`, `Entity`, `EntityType` and `EntityRegistry`.
- `reconcile`, `normalize` and `checkInvariants`.
- Formatting operations: apply, remove, clear, slice, insert and trim.
- Codecs: `EntitiesJsonCodec`, `MarkdownCodec` and `HtmlCodec`.
- `InputRule` with `DelimiterRule` and `LineStartRule`, and `Detector`.
