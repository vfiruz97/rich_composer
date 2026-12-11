---
name: add-codec
description: Add or change a wire format for RichValue in rich_composer_core - a new RichCodec, or new syntax in the JSON, HTML or Markdown codec. Use when asked to export or import messages in another format, or to change what an existing codec writes or reads.
---

# Add or change a codec

Codecs live in `packages/rich_composer_core/lib/src/` and are pure Dart.
They turn a `RichValue` into an external form and back.

## Rules

- Extend `RichCodec<T>`: a stable `id`, `encode`, and `decode` that throws
  `FormatException` on malformed input (or reads leniently by design; say
  which in the doc comment).
- Never throw on a *valid value*, whatever its text: unpaired surrogates,
  CR LF, every character your format treats as syntax.
- Decide and document whether the codec is **lossless**. Lossless means
  `decode(encode(v)) == v` for every valid value, including app-defined
  type ids the codec has never heard of.
- Where an app needs its own syntax for a type, make it an option the app
  passes in, as `MarkdownCodec.tokenLinks` does, never a type id inside the
  codec.
- A codec may take an `EntityRegistry` to tell tokens and blocks apart. It
  defaults to the standard types. It must not hard-code behaviour for ids
  outside the format's own syntax table.
- Changing what an existing codec **writes** is a breaking change. Changing
  what it **reads** to accept more is not. `EntitiesJsonCodec` has a version
  field: a new shape needs a new version and a reader for the old one.

## Nesting

External formats nest; entities overlap. Follow the existing codecs:

1. Cut the text at every entity boundary.
2. Keep a stack of open entities. At each piece, close down to the first
   entity that ends, then reopen what continues.
3. Order what opens together: blocks outermost, tokens innermost.
4. An entity that had to be closed and reopened must come back as **one**
   entity. HTML marks the pieces (`data-c`); Markdown joins touching ranges
   on decode.
5. Where the format has a construct whose content is not parsed (a
   Markdown code span), anything that overlaps it must be written outside
   it. A style over only part of it splits it into pieces, which must read
   back as one range. Types with `EntityType.literal` are the ones whose
   content a reader takes as typed.

## Tests (all three are required)

Put them in `packages/rich_composer_core/test/<name>_codec_test.dart`.

1. **Golden strings.** One case per construct, each asserting the exact
   output *and* that it decodes back. Include: plain text with every
   special character, each type, nested, partly overlapping, a token, a
   block, a style crossing a block boundary, and a style over all and over
   part of inline code.
2. **Lenient reading.** Unclosed, stray and unknown input does not throw.
3. **Randomised.** Reuse `randomValue` from `property_test.dart` with an
   alphabet full of your format's syntax characters, over thousands of
   seeds:
   - lossless codec: `decode(encode(v)) == v`;
   - lossy codec: the text survives exactly, and re-encoding the decoded
     value is stable (`decode(encode(v1)) == v1`).

   Print the seed, the value and the output in the failure `reason`.

When the randomised test fails, do not special-case the seed. Find the
ambiguity in the format and remove it in the encoder; the Markdown codec's
"italic is always innermost" rule came from exactly this.

## Finish

- [ ] Exported from `lib/rich_composer_core.dart`.
- [ ] A table row and a sample in the class doc comment.
- [ ] Listed in the core README and, if apps will use it, shown in the
      example's output panel.
- [ ] `CHANGELOG.md` of the core; marked **Breaking:** if output changed.
- [ ] `docs/decisions.md` for anything lossy or any choice of syntax.
- [ ] Run the `verify` skill.
