import 'package:material_ui/material_ui.dart';

import 'full_screen.dart';
import 'mentions_screen.dart';
import 'ticker_screen.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'rich_composer',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return Scaffold(
      appBar: AppBar(title: const Text('rich_composer')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: const Text('Full-featured composer'),
            subtitle: const Text(
              'Styles, links, quotes, code, mentions, commands, hashtags, '
              'emoji, Markdown shortcuts',
            ),
            onTap: () => open(const FullScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.alternate_email),
            title: const Text('Mentions only'),
            subtitle: const Text('A plain field with @mentions'),
            onTap: () => open(const MentionsScreen()),
          ),
          ListTile(
            leading: const Icon(Icons.show_chart),
            title: const Text(r'Custom token: $ticker'),
            subtitle: const Text('An app-defined token type and trigger'),
            onTap: () => open(const TickerScreen()),
          ),
        ],
      ),
    );
  }
}
