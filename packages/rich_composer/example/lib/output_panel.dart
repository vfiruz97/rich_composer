import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

/// Shows the live value of [controller] in several formats.
class OutputPanel extends StatelessWidget {
  const OutputPanel({super.key, required this.controller});

  final RichComposerController controller;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Raw text'),
              Tab(text: 'JSON'),
              Tab(text: 'Markdown'),
              Tab(text: 'HTML'),
            ],
          ),
          Expanded(
            // Rebuilds on every change of the controller.
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => TabBarView(
                children: [
                  _Output(controller.rawText),
                  _Output(
                    const JsonEncoder.withIndent('  ').convert(
                      controller.encode(
                        const EntitiesJsonCodec(),
                        includeDetected: true,
                      ),
                    ),
                  ),
                  _Output(
                    controller.encode(
                      const MarkdownCodec(),
                      includeDetected: true,
                    ),
                  ),
                  _Output(
                    controller.encode(const HtmlCodec(), includeDetected: true),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Output extends StatelessWidget {
  const _Output(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SelectableText(
        text.isEmpty ? '(empty)' : text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
      ),
    );
  }
}

/// The layout every demo uses: a hint, the composer, and the live output.
class DemoScaffold extends StatelessWidget {
  const DemoScaffold({
    super.key,
    required this.title,
    required this.hint,
    required this.controller,
    required this.composer,
    this.above,
  });

  final String title;
  final String hint;
  final RichComposerController controller;
  final Widget composer;
  final Widget? above;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(hint, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (above != null) above!,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: composer,
          ),
          const Divider(height: 1),
          Expanded(child: OutputPanel(controller: controller)),
        ],
      ),
    );
  }
}
