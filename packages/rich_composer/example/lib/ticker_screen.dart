import 'package:material_ui/material_ui.dart';
import 'package:rich_composer/rich_composer.dart';

import 'data.dart';
import 'output_panel.dart';

/// The id of the app's own token type. Namespaced so it never collides with
/// a built-in type.
const tickerType = 'acme.ticker';

/// An app-defined token: `$` opens a list of stock symbols.
class TickerScreen extends StatefulWidget {
  const TickerScreen({super.key});

  @override
  State<TickerScreen> createState() => _TickerScreenState();
}

class _TickerScreenState extends State<TickerScreen> {
  final _controller = RichComposerController(
    features: [
      const BasicStylesFeature(),
      TokenFeature<Ticker>(
        typeId: tickerType,
        trigger: r'$',
        search: (query) => [
          for (final t in tickers)
            if (t.symbol.startsWith(query.toUpperCase())) t,
        ],
        toToken: (t) =>
            TokenData(display: '\$${t.symbol}', data: {'symbol': t.symbol}),
        // How the token looks in the text.
        style: (base, theme) =>
            base.copyWith(color: Colors.teal, fontWeight: FontWeight.w600),
        // How a suggestion looks in the popup.
        itemBuilder: (context, t, highlighted) => ListTile(
          dense: true,
          selected: highlighted,
          title: Text('\$${t.symbol}'),
          subtitle: Text(t.company),
          trailing: Text(t.price.toStringAsFixed(2)),
        ),
        semanticsName: 'ticker',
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
      title: r'Custom token: $ticker',
      hint:
          r'Type $ and a symbol, for example $AC. The token carries its '
          'own data, shown in the JSON tab.',
      controller: _controller,
      composer: RichComposer(
        controller: _controller,
        placeholder: r'What are you watching? Try $',
        autofocus: true,
        clearOnSubmit: false,
      ),
    );
  }
}
