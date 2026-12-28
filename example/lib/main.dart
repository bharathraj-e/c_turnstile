import 'package:c_turnstile/c_turnstile.dart';
import 'package:flutter/material.dart';

void main() => runApp(const ExampleApp());

/// Cloudflare's sitekeys for testing.
const siteKeys = {
  'Always passes': '1x00000000000000000000AA',
  'Always fails': '2x00000000000000000000AB',
  'Needs interaction': '3x00000000000000000000FF',
  'Invisible, always passes': '1x00000000000000000000BB',
  'Invisible, always fails': '2x00000000000000000000BB',
};

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'c_turnstile',
        theme: ThemeData(colorSchemeSeed: Colors.orange),
        home: const ExamplePage(),
      );
}

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  final _controller = TurnstileController();
  String _siteKey = siteKeys.values.first;
  TurnstileSize _size = TurnstileSize.normal;
  bool _onDemand = false;
  bool _visible = true;
  String _result = 'No token requested yet';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(String name, Future<String> Function() getToken) async {
    setState(() => _result = '$name: waiting');
    String result;
    try {
      result = 'got ${await getToken()}';
    } on TurnstileException catch (error) {
      result = '$error';
    }
    if (mounted) setState(() => _result = '$name: $result');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('c_turnstile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                DropdownMenu(
                  label: const Text('Sitekey'),
                  width: 300,
                  initialSelection: _siteKey,
                  onSelected: (key) => setState(() => _siteKey = key!),
                  dropdownMenuEntries: [
                    for (final MapEntry(:key, :value) in siteKeys.entries)
                      DropdownMenuEntry(value: value, label: key),
                  ],
                ),
                SegmentedButton(
                  segments: [
                    for (final size in TurnstileSize.values)
                      ButtonSegment(value: size, label: Text(size.name)),
                  ],
                  selected: {_size},
                  onSelectionChanged: (sizes) =>
                      setState(() => _size = sizes.single),
                ),
                SwitchListTile(
                  title: const Text('Hidden until needed, runs on request'),
                  value: _onDemand,
                  onChanged: (value) => setState(() => _onDemand = value),
                ),
                SwitchListTile(
                  title: const Text('Show the widget'),
                  value: _visible,
                  onChanged: (value) => setState(() => _visible = value),
                ),
                if (_visible)
                  TurnstileWidget(
                    siteKey: _siteKey,
                    controller: _controller,
                    options: TurnstileOptions(
                      action: 'example',
                      size: _size,
                      appearance: _onDemand
                          ? TurnstileAppearance.interactionOnly
                          : TurnstileAppearance.always,
                      execution: _onDemand
                          ? TurnstileExecution.execute
                          : TurnstileExecution.render,
                    ),
                  ),
                ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => Text(
                    'Status: ${_controller.status.name}\n'
                    'Token: ${_controller.token ?? '-'}\n'
                    'Error: ${_controller.error ?? '-'}',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: _visible
                          ? () => _run('Widget', _controller.getToken)
                          : null,
                      child: const Text('Get token'),
                    ),
                    OutlinedButton(
                      onPressed: _visible ? _controller.reset : null,
                      child: const Text('Reset'),
                    ),
                    OutlinedButton(
                      onPressed: () => _run(
                        'Without widget',
                        () => Turnstile.getToken(
                          siteKey: _siteKey,
                          action: 'example',
                        ),
                      ),
                      child: const Text('Get token without widget'),
                    ),
                  ],
                ),
                Text(_result),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
