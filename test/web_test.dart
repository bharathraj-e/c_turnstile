@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:c_turnstile/c_turnstile.dart';
import 'package:c_turnstile/src/platform/platform_web.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

/// Stands in for `window.turnstile`.
class FakeTurnstile {
  FakeTurnstile() {
    final api = JSObject();
    api['render'] = ((web.HTMLElement container, JSObject parameters) {
      if (rejectRender) return null;
      final id = 'widget-${widgets.length}';
      widgets.add(FakeWidget(id, container, parameters));
      // Real widgets have a size of their own.
      container.append(web.HTMLDivElement()..style.height = '${height}px');
      return id.toJS;
    }).toJS;
    api['execute'] = ((JSString id) => calls.add('execute ${id.toDart}')).toJS;
    api['reset'] = ((JSString id) => calls.add('reset ${id.toDart}')).toJS;
    api['remove'] = ((JSString id) => calls.add('remove ${id.toDart}')).toJS;
    globalContext['turnstile'] = api;
  }

  final widgets = <FakeWidget>[];
  final calls = <String>[];
  bool rejectRender = false;
  int height = 65;
}

class FakeWidget {
  FakeWidget(this.id, this.container, this.parameters);

  final String id;
  final web.HTMLElement container;
  final JSObject parameters;

  JSAny? send(String callback, [String? value]) =>
      (parameters[callback]! as JSFunction).callAsFunction(null, value?.toJS);
}

/// Stands in for the platform view.
class FakeHostView extends StatefulWidget {
  const FakeHostView(this.onElementCreated, {super.key});

  final ElementCreatedCallback onElementCreated;

  @override
  State<FakeHostView> createState() => _FakeHostViewState();
}

class _FakeHostViewState extends State<FakeHostView> {
  final _element = web.HTMLDivElement();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onElementCreated(_element);
      web.document.body!.append(_element);
    });
  }

  @override
  void dispose() {
    _element.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  late FakeTurnstile fake;

  setUp(() {
    fake = FakeTurnstile();
    debugHostViewBuilder = FakeHostView.new;
  });
  tearDown(() => globalContext.delete('turnstile'.toJS));

  /// Pumps frames until [condition] holds, giving the browser time to work.
  Future<void> pumpUntil(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(condition(), isTrue, reason: 'Timed out');
  }

  Widget app(List<Widget> children) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: children),
      );

  group('TurnstileWidget', () {
    testWidgets('renders with its sitekey and options', (tester) async {
      await tester.pumpWidget(app([
        const TurnstileWidget(
          siteKey: 'key',
          options: TurnstileOptions(action: 'login'),
        ),
      ]));
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      final parameters = fake.widgets.single.parameters;
      expect(parameters['sitekey'].dartify(), 'key');
      expect(parameters['action'].dartify(), 'login');
      expect(fake.widgets.single.container.isConnected, isTrue);
    });

    testWidgets('keeps the events of two widgets apart', (tester) async {
      final first = <String>[], second = <String>[];
      await tester.pumpWidget(app([
        TurnstileWidget(siteKey: 'first', onToken: first.add),
        TurnstileWidget(siteKey: 'second', onToken: second.add),
      ]));
      await pumpUntil(tester, () => fake.widgets.length == 2);
      for (final widget in fake.widgets) {
        widget.send(
            'callback', 'for ${widget.parameters['sitekey'].dartify()}');
      }
      expect(first, ['for first']);
      expect(second, ['for second']);
    });

    testWidgets('reports every event', (tester) async {
      final events = <String>[];
      final controller = TurnstileController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(app([
        TurnstileWidget(
          siteKey: 'key',
          controller: controller,
          onToken: (token) => events.add(token),
          onError: (error) => events.add('error ${error.code}'),
          onExpired: () => events.add('expired'),
          onTimeout: () => events.add('timeout'),
          onBeforeInteractive: () => events.add('before'),
          onAfterInteractive: () => events.add('after'),
        ),
      ]));
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      final widget = fake.widgets.single;
      expect(controller.status, TurnstileStatus.running);

      widget.send('before-interactive-callback');
      expect(controller.status, TurnstileStatus.interactive);
      widget.send('timeout-callback');
      expect(controller.status, TurnstileStatus.running);
      widget.send('after-interactive-callback');
      widget.send('callback', 'token');
      expect(controller.status, TurnstileStatus.solved);
      expect(controller.token, 'token');
      widget.send('expired-callback');
      expect(controller.status, TurnstileStatus.expired);
      expect(controller.token, isNull);
      expect(widget.send('error-callback', '300030').dartify(), isTrue);
      expect(controller.status, TurnstileStatus.failed);
      expect(controller.error!.code, '300030');

      expect(events, [
        'before',
        'timeout',
        'after',
        'token',
        'expired',
        'error 300030',
      ]);
    });

    testWidgets('removes the Turnstile widget when disposed', (tester) async {
      final tokens = <String>[];
      await tester.pumpWidget(
        app([TurnstileWidget(siteKey: 'key', onToken: tokens.add)]),
      );
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      await tester.pumpWidget(app([]));
      expect(fake.calls, ['remove widget-0']);
      fake.widgets.single.send('callback', 'late');
      expect(tokens, isEmpty);
    });

    testWidgets('renders again when it comes back', (tester) async {
      const widget = TurnstileWidget(siteKey: 'key');
      await tester.pumpWidget(app([widget]));
      await pumpUntil(tester, () => fake.widgets.length == 1);
      await tester.pumpWidget(app([]));
      await tester.pumpWidget(app([widget]));
      await pumpUntil(tester, () => fake.widgets.length == 2);
    });

    testWidgets('restarts only when the options change', (tester) async {
      Widget build(String action) => app([
            TurnstileWidget(
              siteKey: 'key',
              options: TurnstileOptions(action: action),
            ),
          ]);
      await tester.pumpWidget(build('a'));
      await pumpUntil(tester, () => fake.widgets.length == 1);
      await tester.pumpWidget(build('a'));
      await tester.pump();
      expect(fake.widgets, hasLength(1));
      await tester.pumpWidget(build('b'));
      await pumpUntil(tester, () => fake.widgets.length == 2);
      expect(fake.calls, ['remove widget-0']);
    });

    testWidgets('moves to a new view for the flexible size', (tester) async {
      Widget build(TurnstileSize size) => app([
            TurnstileWidget(
              siteKey: 'key',
              options: TurnstileOptions(size: size),
            ),
          ]);
      await tester.pumpWidget(build(TurnstileSize.normal));
      await pumpUntil(tester, () => fake.widgets.length == 1);
      await tester.pumpWidget(build(TurnstileSize.flexible));
      await pumpUntil(tester, () => fake.widgets.length == 2);
      expect(fake.calls, ['remove widget-0']);
      expect(fake.widgets.last.container.isConnected, isTrue);
    });

    testWidgets('takes the height of its content', (tester) async {
      fake.height = 0;
      await tester.pumpWidget(app([
        const TurnstileWidget(
          siteKey: 'key',
          options: TurnstileOptions(
            appearance: TurnstileAppearance.interactionOnly,
          ),
        ),
      ]));
      double height() => tester.getSize(find.byType(TurnstileWidget)).height;
      expect(height(), 1);
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      (fake.widgets.single.container.firstElementChild! as web.HTMLElement)
          .style
          .height = '65px';
      await pumpUntil(tester, () => height() == 65);
    });

    testWidgets('keeps its height while Flutter hides it', (tester) async {
      await tester.pumpWidget(app([const TurnstileWidget(siteKey: 'key')]));
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      final view = fake.widgets.single.container.parentElement!;
      (view as web.HTMLElement).style.display = 'none';
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(tester.getSize(find.byType(TurnstileWidget)).height, 65);
    });

    testWidgets('can recover when Turnstile rejects it', (tester) async {
      fake.rejectRender = true;
      final controller = TurnstileController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        app([TurnstileWidget(siteKey: 'key', controller: controller)]),
      );
      await pumpUntil(
        tester,
        () => controller.status == TurnstileStatus.failed,
      );
      expect(controller.error!.type, TurnstileErrorType.configuration);
      fake.rejectRender = false;
      controller.reset();
      expect(fake.widgets, hasLength(1));
      expect(controller.status, TurnstileStatus.running);
    });
  });

  group('TurnstileController', () {
    late TurnstileController controller;
    setUp(() => controller = TurnstileController());
    tearDown(() => controller.dispose());

    Future<FakeWidget> show(
      WidgetTester tester, [
      TurnstileOptions options = const TurnstileOptions(),
    ]) async {
      await tester.pumpWidget(app([
        TurnstileWidget(
          siteKey: 'key',
          options: options,
          controller: controller,
        ),
      ]));
      await pumpUntil(tester, () => fake.widgets.isNotEmpty);
      return fake.widgets.single;
    }

    const manual = TurnstileOptions(execution: TurnstileExecution.execute);

    test('throws when it is not attached', () {
      expect(controller.getToken, throwsStateError);
      expect(controller.reset, throwsStateError);
    });

    testWidgets('getToken waits for the token', (tester) async {
      final widget = await show(tester);
      final token = controller.getToken();
      widget.send('callback', 'token');
      expect(await token, 'token');
      expect(await controller.getToken(), 'token');
      expect(fake.calls, isEmpty);
    });

    testWidgets('getToken starts a manual challenge', (tester) async {
      final widget = await show(tester, manual);
      expect(controller.status, TurnstileStatus.idle);
      final token = controller.getToken();
      expect(controller.status, TurnstileStatus.running);
      expect(fake.calls, ['execute widget-0']);
      widget.send('callback', 'one');
      expect(await token, 'one');

      controller.reset();
      expect(controller.status, TurnstileStatus.idle);
      final next = controller.getToken();
      widget.send('callback', 'two');
      expect(await next, 'two');
      expect(fake.calls, [
        'execute widget-0',
        'reset widget-0',
        'execute widget-0',
      ]);
    });

    testWidgets('getToken works before the widget is ready', (tester) async {
      await tester.pumpWidget(app([
        TurnstileWidget(
          siteKey: 'key',
          options: manual,
          controller: controller,
        ),
      ]));
      final token = controller.getToken();
      await pumpUntil(tester, () => fake.calls.isNotEmpty);
      expect(fake.calls, ['execute widget-0']);
      fake.widgets.single.send('callback', 'token');
      expect(await token, 'token');
    });

    for (final size in TurnstileSize.values) {
      testWidgets('getToken survives a change to size ${size.name}',
          (tester) async {
        TurnstileOptions options(String action, TurnstileSize size) =>
            TurnstileOptions(
              action: action,
              size: size,
              execution: TurnstileExecution.execute,
            );
        await show(tester, options('a', TurnstileSize.normal));
        final before = controller.getToken();
        await tester.pumpWidget(app([
          TurnstileWidget(
            siteKey: 'key',
            options: options('b', size),
            controller: controller,
          ),
        ]));
        final after = controller.getToken();
        await pumpUntil(tester, () => fake.widgets.length == 2);
        expect(fake.calls, [
          'execute widget-0',
          'remove widget-0',
          'execute widget-1',
        ]);
        fake.widgets.last.send('callback', 'token');
        expect(await before, 'token');
        expect(await after, 'token');
      });
    }

    testWidgets('waits for the new view after a size change', (tester) async {
      await show(tester, manual);
      expect(controller.status, TurnstileStatus.idle);
      await tester.pumpWidget(app([
        TurnstileWidget(
          siteKey: 'key',
          options: const TurnstileOptions(
            size: TurnstileSize.flexible,
            execution: TurnstileExecution.execute,
          ),
          controller: controller,
        ),
      ]));
      final token = controller.getToken();
      await pumpUntil(tester, () => fake.calls.contains('execute widget-1'));
      fake.widgets.last.send('callback', 'token');
      expect(await token, 'token');
    });

    testWidgets('getToken survives errors that Turnstile retries',
        (tester) async {
      final widget = await show(tester);
      final token = controller.getToken();
      widget.send('error-callback', '300030');
      widget.send('callback', 'token');
      expect(await token, 'token');
    });

    testWidgets('getToken throws on final errors', (tester) async {
      final widget = await show(tester);
      final token = controller.getToken();
      final expectation = expectLater(
        token,
        throwsA(
            isA<TurnstileException>().having((e) => e.code, 'code', '110200')),
      );
      widget.send('error-callback', '110200');
      await expectation;
    });

    testWidgets('getToken throws when the widget is removed', (tester) async {
      await show(tester);
      final expectation = expectLater(
        controller.getToken(),
        throwsA(isA<TurnstileException>()
            .having((e) => e.type, 'type', TurnstileErrorType.cancelled)),
      );
      await tester.pumpWidget(app([]));
      await expectation;
      expect(controller.isAttached, isFalse);
    });

    testWidgets('can move to another widget', (tester) async {
      await show(tester);
      await tester.pumpWidget(app([
        const SizedBox(),
        TurnstileWidget(
          key: UniqueKey(),
          siteKey: 'other',
          controller: controller,
        ),
      ]));
      await pumpUntil(tester, () => fake.widgets.length == 2);
      expect(controller.isAttached, isTrue);
      fake.widgets.last.send('callback', 'token');
      expect(controller.token, 'token');
    });
  });

  group('Turnstile.getToken', () {
    Future<FakeWidget> nextWidget() async {
      while (fake.widgets.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      return fake.widgets.single;
    }

    test('returns the token and cleans up', () async {
      final token = Turnstile.getToken(siteKey: 'key', action: 'login');
      final widget = await nextWidget();
      expect(widget.parameters['appearance'].dartify(), 'interaction-only');
      expect(widget.container.isConnected, isTrue);
      widget.send('callback', 'token');
      expect(await token, 'token');
      expect(fake.calls, ['remove widget-0']);
      expect(widget.container.isConnected, isFalse);
    });

    test('times out with the last error', () async {
      final expectation = expectLater(
        Turnstile.getToken(
          siteKey: 'key',
          timeout: const Duration(milliseconds: 100),
        ),
        throwsA(
            isA<TurnstileException>().having((e) => e.code, 'code', '300030')),
      );
      (await nextWidget()).send('error-callback', '300030');
      await expectation;
      expect(fake.calls, ['remove widget-0']);
    });

    test('does not time out while the visitor interacts', () async {
      final token = Turnstile.getToken(
        siteKey: 'key',
        timeout: const Duration(milliseconds: 50),
      );
      final widget = await nextWidget();
      widget.send('before-interactive-callback');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      widget.send('after-interactive-callback');
      widget.send('callback', 'token');
      expect(await token, 'token');
    });

    test('rejects invalid options', () {
      expect(
        Turnstile.getToken(siteKey: 'key', action: 'not valid'),
        throwsArgumentError,
      );
    });
  });

  group('Turnstile.load', () {
    web.HTMLScriptElement? script() => web.document.querySelector(
          'script[src*="challenges.cloudflare.com"]',
        ) as web.HTMLScriptElement?;

    setUp(() => globalContext.delete('turnstile'.toJS));
    tearDown(() => script()?.remove());

    test('ignores an element with the id "turnstile"', () async {
      final element = web.HTMLDivElement()..id = 'turnstile';
      web.document.body!.append(element);
      addTearDown(() => element.remove());
      final loaded = Turnstile.load();
      expect(script(), isNotNull);
      FakeTurnstile();
      script()!.dispatchEvent(web.Event('load'));
      await loaded;
    });

    test('adds one script with the nonce, and can retry', () async {
      final first = Turnstile.load(nonce: 'abc');
      final second = Turnstile.load();
      expect(script()!.nonce, 'abc');
      final failures = Future.wait([
        for (final load in [first, second])
          expectLater(
            load,
            throwsA(isA<TurnstileException>()
                .having((e) => e.type, 'type', TurnstileErrorType.scriptLoad)),
          ),
      ]);
      script()!.dispatchEvent(web.Event('error'));
      await failures;
      expect(script(), isNull);

      final retry = Turnstile.load();
      expect(script(), isNotNull);
      FakeTurnstile();
      script()!.dispatchEvent(web.Event('load'));
      await retry;
    });

    test('uses a script that the page already has', () async {
      final own = web.HTMLScriptElement()
        ..type = 'text/plain'
        ..src = 'https://challenges.cloudflare.com/turnstile/v0/api.js';
      web.document.head!.append(own);
      addTearDown(() => own.remove());
      final loaded = Turnstile.load();
      unawaited(Future<void>.delayed(
        const Duration(milliseconds: 100),
        FakeTurnstile.new,
      ));
      await loaded;
      expect(
        web.document
            .querySelectorAll('script[src*="challenges.cloudflare.com"]')
            .length,
        1,
      );
    });
  });
}
