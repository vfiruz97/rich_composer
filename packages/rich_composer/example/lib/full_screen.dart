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

  late final _controller = RichComposerController(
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
      // :emoji shortcodes.
      EmojiFeature<String>(
        search: (q) => [
          for (final e in emoji.entries)
            if (e.key.startsWith(q)) e.value,
        ],
        toText: (e) => e,
      ),
    ],
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DemoScaffold(
      title: 'Full-featured composer',
      hint:
          'Select text for the toolbar. Try **bold**, _italic_, `code`, '
          '> quote, @ann, /help, #topic, :smi and https://flutter.dev. '
          'Enter sends on desktop; Shift+Enter adds a line.',
      controller: _controller,
      above: _SentMessages(messages: _sent, controller: _controller),
      composer: RichComposer(
        key: _composer,
        controller: _controller,
        placeholder: 'Message',
        autofocus: true,
        // Send typed web addresses as links.
        submitDetected: true,
        onSubmit: (value) => setState(() => _sent.add(value)),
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
  const _SentMessages({required this.messages, required this.controller});

  final List<RichValue> messages;
  final RichComposerController controller;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final message in messages.reversed.take(2).toList().reversed)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text.rich(
                buildRichSpan(
                  value: message,
                  stylers: controller.registry,
                  theme: RichComposerTheme.of(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
