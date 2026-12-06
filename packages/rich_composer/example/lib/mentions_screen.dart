import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

import 'data.dart';
import 'output_panel.dart';

/// A plain text field whose only extra is @mentions.
class MentionsScreen extends StatefulWidget {
  const MentionsScreen({super.key});

  @override
  State<MentionsScreen> createState() => _MentionsScreenState();
}

class _MentionsScreenState extends State<MentionsScreen> {
  // No styles, no toolbar: the feature list is the whole configuration.
  final _controller = RichComposerController(
    features: [
      MentionFeature<User>(
        search: searchUsers,
        toToken: (u) => TokenData(display: '@${u.name}', data: {'id': u.id}),
        itemBuilder: (context, u, highlighted) => ListTile(
          dense: true,
          selected: highlighted,
          title: Text(u.name),
          trailing: Text(u.role),
        ),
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
    final theme = Theme.of(context);
    return Theme(
      // Draw mentions as pills.
      data: theme.copyWith(
        extensions: [
          RichComposerTheme.fallback(theme).copyWith(
            tokenBackgroundColor: theme.colorScheme.primary.withValues(
              alpha: 0.12,
            ),
          ),
        ],
      ),
      child: DemoScaffold(
        title: 'Mentions only',
        hint:
            'Type @ and pick a person with the arrow keys and Enter, or '
            'tap. A mention is one unit: Backspace removes it whole and the '
            'caret never lands inside it.',
        controller: _controller,
        composer: RichComposer(
          controller: _controller,
          placeholder: 'Write a comment',
          autofocus: true,
          clearOnSubmit: false,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Write a comment',
          ),
        ),
      ),
    );
  }
}
