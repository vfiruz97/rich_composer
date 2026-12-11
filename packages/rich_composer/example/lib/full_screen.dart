import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

import 'data.dart';
import 'output_panel.dart';

/// Every feature switched on.
class FullScreen extends StatefulWidget {
  const FullScreen({super.key});

  @override
  State<FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<FullScreen> {
  final _composer = GlobalKey<RichComposerState>();
  final _sent = <RichValue>[];

  /// The index in [_sent] of the message being edited, or null.
  int? _editing;

  late final _controller = RichComposerController(
    // Pasted text is read as Markdown, so a message copied as
    // `**bold**` or with a fenced code block arrives formatted.
    parseMarkdownOnPaste: true,
    features: [
      // Bold, italic, underline, strikethrough.
      const BasicStylesFeature(),
      // Inline monospace and spoilers.
      const CodeFeature(),
      const SpoilerFeature(),
      // Links, plus typed web addresses drawn as links.
      const LinkFeature(detect: true),
      const ClearFormattingFeature(),
      // Blocks.
      const QuoteFeature(),
      const CodeBlockFeature(),
      // @mentions.
      MentionFeature<User>(
        search: searchUsers,
        toToken: (u) => TokenData(display: '@${u.name}', data: {'id': u.id}),
        allowSpaces: true,
        itemBuilder: (context, u, highlighted) => ListTile(
          dense: true,
          selected: highlighted,
          leading: CircleAvatar(radius: 14, child: Text(u.name[0])),
          title: Text(u.name),
          subtitle: Text(u.role),
        ),
      ),
      // /commands, only at the start of the message.
      CommandFeature<String>(
        search: (q) => commands.keys.where((c) => c.startsWith(q)).toList(),
        toToken: (name) => TokenData(display: '/$name', data: {'name': name}),
        itemBuilder: (context, name, highlighted) => ListTile(
          dense: true,
          selected: highlighted,
          title: Text('/$name'),
          subtitle: Text(commands[name]!),
        ),
      ),
      // #hashtags: suggested, or made from whatever was typed.
      HashtagFeature(
        search: (q) => topics.where((t) => t.startsWith(q)).toList(),
      ),
      // :emoji shortcodes. Picking one that has skin tones shows them as a
      // second strip instead of inserting at once.
      EmojiFeature<Emoji>(
        search: (q) => [
          for (final e in emoji.entries)
            if (e.key.startsWith(q)) e.value,
        ],
        toText: (e) => e.text,
        onPick: (e, query) => e.tones.isEmpty
            ? null
            : ShowSuggestions([
                Emoji(e.text),
                for (final tone in e.tones) Emoji(tone),
              ]),
      ),
    ],
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Puts a sent message back into the field, formatting and all. The
  /// value is what the composer produced, so nothing has to be parsed.
  void _edit(int index) {
    setState(() => _editing = index);
    _controller.richValue = _sent[index];
  }

  @override
  Widget build(BuildContext context) {
    return DemoScaffold(
      title: 'Full-featured composer',
      hint:
          'Select text for the toolbar. Try **bold**, _italic_, `code`, '
          '> quote, ``` then a line break, @ann, /help, #topic, :smi, :thu '
          '(skin tones) and https://flutter.dev. Arrow down or right at '
          'the end leaves a quote, a code block or monospace. Pasted '
          'Markdown is formatted; tap a sent message to edit it. '
          'Enter sends on desktop; Shift+Enter adds a line.',
      controller: _controller,
      above: _SentMessages(
        messages: _sent,
        controller: _controller,
        editing: _editing,
        onEdit: _edit,
      ),
      composer: RichComposer(
        key: _composer,
        controller: _controller,
        placeholder: 'Message',
        autofocus: true,
        // Send typed web addresses as links.
        submitDetected: true,
        onSubmit: (value) => setState(() {
          final editing = _editing;
          if (editing == null) {
            _sent.add(value);
          } else {
            _sent[editing] = value;
            _editing = null;
          }
        }),
        trailing: [
          IconButton(
            icon: const Icon(Icons.send),
            tooltip: 'Send',
            onPressed: () => _composer.currentState?.submit(),
          ),
        ],
      ),
    );
  }
}

/// The last sent messages, drawn with the same styles as the composer.
class _SentMessages extends StatelessWidget {
  const _SentMessages({
    required this.messages,
    required this.controller,
    required this.editing,
    required this.onEdit,
  });

  final List<RichValue> messages;
  final RichComposerController controller;
  final int? editing;
  final ValueChanged<int> onEdit;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (
            var i = messages.length > 2 ? messages.length - 2 : 0;
            i < messages.length;
            i++
          )
            Tooltip(
              message: 'Tap to edit',
              child: GestureDetector(
                onTap: () => onEdit(i),
                child: Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: i == editing
                        ? scheme.tertiaryContainer
                        : scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  // Draws the quote bar, code panels and rounded
                  // backgrounds the same way the composer does, inside
                  // its own padding.
                  child: RichMessage(
                    value: messages[i],
                    stylers: controller.registry,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
