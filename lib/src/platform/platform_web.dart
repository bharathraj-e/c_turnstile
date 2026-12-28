// Internal: not exported by the package.
// ignore_for_file: public_member_api_docs

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../turnstile_exception.dart';
import '../turnstile_options.dart';
import 'platform_interface.dart';

const bool isTurnstileSupported = true;

const _scriptUrl =
    'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

extension type _TurnstileApi._(JSObject _) implements JSObject {
  external String? render(web.HTMLElement container, JSObject parameters);
  external void execute(String widgetId);
  external void reset(String widgetId);
  external void remove(String widgetId);
}

_TurnstileApi? get _api {
  final value = globalContext['turnstile'];
  // An element with the id "turnstile" is also exposed as window.turnstile.
  if (value.isA<JSObject>() && (value as JSObject).has('render')) {
    return value as _TurnstileApi;
  }
  return null;
}

Future<void>? _loading;

Future<void> loadTurnstileScript({String? nonce, required Duration timeout}) {
  if (_api != null) return Future.value();
  return _loading ??= _load(nonce, timeout).whenComplete(() {
    // Lets a later call try again if this one failed.
    _loading = null;
  });
}

Future<void> _load(String? nonce, Duration timeout) async {
  final existing = web.document.querySelector(
    'script[src*="challenges.cloudflare.com/turnstile/"]',
  );
  if (existing != null) return _waitForApi(timeout);

  final script = web.HTMLScriptElement()
    ..src = _scriptUrl
    ..async = true;
  if (nonce != null) script.nonce = nonce;

  final done = Completer<void>();
  void fail(String message) {
    if (done.isCompleted) return;
    script.remove();
    done.completeError(_scriptError(message));
  }

  script
    ..onload = ((web.Event _) {
      if (done.isCompleted) return;
      if (_api == null) {
        fail('The Turnstile script loaded but did not initialize.');
      } else {
        done.complete();
      }
    }).toJS
    ..onerror = ((JSAny? _) {
      fail(
        'The Turnstile script could not be loaded. Check the network, ad '
        'blockers and your Content Security Policy.',
      );
    }).toJS;
  final timer = Timer(timeout, () {
    fail('The Turnstile script did not load in time.');
  });
  web.document.head!.append(script);

  try {
    await done.future;
  } finally {
    timer.cancel();
  }
}

/// Waits for a script tag that the page itself added.
Future<void> _waitForApi(Duration timeout) async {
  final watch = Stopwatch()..start();
  while (_api == null) {
    if (watch.elapsed > timeout) {
      throw _scriptError('The Turnstile script on the page did not load.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

TurnstileException _scriptError(String message) => TurnstileException(
      TurnstileErrorType.scriptLoad,
      message,
      isRetryable: true,
    );

/// Replaces the platform view in tests, because Flutter's test environment does
/// not create platform views.
@visibleForTesting
Widget Function(ElementCreatedCallback onElementCreated)? debugHostViewBuilder;

Widget buildTurnstileHostView({
  required void Function(TurnstileHost host) onCreated,
  required void Function(Size size) onResize,
  required bool fillWidth,
}) {
  void onElementCreated(Object element) {
    final container = web.HTMLDivElement()
      ..style.width = fillWidth ? '100%' : 'fit-content';
    (element as web.HTMLElement).append(container);

    // Flutter attaches the element to the page a little later.
    var attempts = 0;
    void waitUntilAttached() {
      if (container.isConnected) {
        onCreated(_WebTurnstileHost(container, onResize: onResize));
      } else if (++attempts < 600) {
        web.window.requestAnimationFrame(
          ((JSNumber _) => waitUntilAttached()).toJS,
        );
      }
    }

    waitUntilAttached();
  }

  return debugHostViewBuilder?.call(onElementCreated) ??
      HtmlElementView.fromTagName(
        tagName: 'div',
        onElementCreated: onElementCreated,
      );
}

TurnstileHost createOverlayTurnstileHost() {
  final container = web.HTMLDivElement()
    ..style.position = 'fixed'
    ..style.bottom = '16px'
    ..style.left = '50%'
    ..style.transform = 'translateX(-50%)'
    ..style.zIndex = '2147483647';
  web.document.body!.append(container);
  return _WebTurnstileHost(container);
}

class _WebTurnstileHost implements TurnstileHost {
  _WebTurnstileHost(this._container, {void Function(Size size)? onResize})
      : _onResize = onResize;

  final web.HTMLElement _container;
  final void Function(Size size)? _onResize;
  web.ResizeObserver? _observer;
  String? _widgetId;

  /// Identifies the current render, so that late events of a replaced or
  /// removed widget can be ignored.
  int _generation = 0;

  @override
  bool get isRendered => _widgetId != null;

  @override
  void render({
    required String siteKey,
    required TurnstileOptions options,
    required TurnstileCallbacks callbacks,
  }) {
    _removeWidget();
    final generation = _generation;

    JSFunction callback(void Function(JSAny? value) handler) =>
        (([JSAny? value]) {
          if (generation == _generation) handler(value);
        }).toJS;

    final parameters = options.toRenderParameters().jsify()! as JSObject;
    parameters['sitekey'] = siteKey.toJS;
    parameters['callback'] = callback(
      (token) => callbacks.onToken((token! as JSString).toDart),
    );
    parameters['expired-callback'] = callback((_) => callbacks.onExpired());
    parameters['timeout-callback'] = callback((_) => callbacks.onTimeout());
    parameters['before-interactive-callback'] = callback(
      (_) => callbacks.onBeforeInteractive(),
    );
    parameters['after-interactive-callback'] = callback(
      (_) => callbacks.onAfterInteractive(),
    );
    parameters['unsupported-callback'] = callback(
      (_) => callbacks.onError(
        const TurnstileException(
          TurnstileErrorType.unsupportedBrowser,
          "Turnstile does not support the visitor's browser.",
        ),
      ),
    );
    parameters['error-callback'] = (([JSAny? code]) {
      if (generation == _generation) {
        callbacks.onError(
          TurnstileException.fromCode('${code.dartify() ?? 'unknown'}'),
        );
      }
      // Tells Turnstile that the error was handled.
      return true.toJS;
    }).toJS;

    try {
      _widgetId = _api!.render(_container, parameters);
    } catch (error) {
      throw TurnstileException(TurnstileErrorType.configuration, '$error');
    }
    if (_widgetId == null) {
      throw const TurnstileException(
        TurnstileErrorType.configuration,
        'Turnstile rejected the widget. See the browser console for details.',
      );
    }
    _observeSize();
  }

  void _observeSize() {
    final onResize = _onResize;
    if (onResize == null || _observer != null) return;
    _observer = web.ResizeObserver(
      ((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver __) {
        // Flutter takes the element out of the layout while it is scrolled out
        // of view. That says nothing about the size of the content.
        if (_container.getClientRects().length == 0) return;
        onResize(
          Size(
            _container.offsetWidth.toDouble(),
            _container.offsetHeight.toDouble(),
          ),
        );
      }).toJS,
    )..observe(_container);
  }

  @override
  void execute() {
    if (_widgetId case final id?) _api!.execute(id);
  }

  @override
  void reset() {
    if (_widgetId case final id?) _api!.reset(id);
  }

  void _removeWidget() {
    _generation++;
    if (_widgetId case final id?) {
      _widgetId = null;
      _api?.remove(id);
    }
  }

  @override
  void dispose() {
    _observer?.disconnect();
    _observer = null;
    _removeWidget();
    _container.remove();
  }
}
