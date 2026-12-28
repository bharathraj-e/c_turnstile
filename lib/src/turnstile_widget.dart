import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'platform/platform.dart';
import 'turnstile_exception.dart';
import 'turnstile_options.dart';

part 'turnstile_controller.dart';

/// Shows a Cloudflare Turnstile widget.
///
/// ```dart
/// TurnstileWidget(
///   siteKey: '1x00000000000000000000AA',
///   onToken: (token) => setState(() => _token = token),
/// )
/// ```
///
/// The widget is one pixel high while Turnstile shows nothing, for example with
/// [TurnstileAppearance.interactionOnly].
///
/// On platforms other than the web it is empty and calls [onError] with
/// [TurnstileErrorType.unsupportedPlatform].
class TurnstileWidget extends StatefulWidget {
  /// Creates a Turnstile widget.
  const TurnstileWidget({
    super.key,
    required this.siteKey,
    this.options = const TurnstileOptions(),
    this.controller,
    this.onToken,
    this.onError,
    this.onExpired,
    this.onTimeout,
    this.onBeforeInteractive,
    this.onAfterInteractive,
  });

  /// The sitekey from the Cloudflare dashboard.
  final String siteKey;

  /// Widget settings. The challenge restarts when these change.
  final TurnstileOptions options;

  /// Controls the widget and exposes its state.
  final TurnstileController? controller;

  /// Called with each new token.
  ///
  /// Your server must check it with the Siteverify API. A token is valid once,
  /// for five minutes.
  final ValueChanged<String>? onToken;

  /// Called when the challenge fails.
  final ValueChanged<TurnstileException>? onError;

  /// Called when the token expires.
  final VoidCallback? onExpired;

  /// Called when the visitor does not complete an interactive challenge in
  /// time.
  final VoidCallback? onTimeout;

  /// Called before the visitor is asked to interact.
  final VoidCallback? onBeforeInteractive;

  /// Called when the visitor is done interacting.
  final VoidCallback? onAfterInteractive;

  @override
  State<TurnstileWidget> createState() => _TurnstileWidgetState();
}

class _TurnstileWidgetState extends State<TurnstileWidget> {
  /// Flutter does not lay out platform views without a height, so with zero the
  /// widget could never grow again.
  static const _hiddenHeight = 1.0;

  TurnstileController? _ownController;
  late TurnstileController _controller;
  TurnstileHost? _host;
  bool _scriptLoading = false;
  bool _scriptReady = false;
  double? _contentHeight;

  static bool _fillsWidth(TurnstileWidget widget) =>
      widget.options.size == TurnstileSize.flexible;

  @override
  void initState() {
    super.initState();
    widget.options.validate();
    _controller = widget.controller ?? (_ownController = TurnstileController());
    _controller._attach(this);
    // Errors must not reach the callbacks while the tree is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadScript());
  }

  @override
  void didUpdateWidget(TurnstileWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controllerChanged = widget.controller != oldWidget.controller;
    if (controllerChanged) {
      _controller._detach(this);
      _ownController?.dispose();
      _ownController = null;
      _controller =
          widget.controller ?? (_ownController = TurnstileController());
      _controller._attach(this);
    }
    if (controllerChanged ||
        widget.siteKey != oldWidget.siteKey ||
        widget.options != oldWidget.options) {
      widget.options.validate();
      if (_fillsWidth(widget) != _fillsWidth(oldWidget)) {
        // This build replaces the platform view.
        _host?.dispose();
        _host = null;
        _contentHeight = null;
        _controller._waitForView();
      }
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scriptReady ? _render() : _loadScript(),
      );
    }
  }

  @override
  void dispose() {
    _host?.dispose();
    _controller._detach(this);
    _ownController?.dispose();
    super.dispose();
  }

  /// Updates the controller, unless it has moved on to another widget.
  void _update(
    TurnstileStatus status, {
    String? token,
    TurnstileException? error,
    bool failPending = false,
  }) {
    if (_controller._state != this) return;
    _controller._update(
      status,
      token: token,
      error: error,
      failPending: failPending,
    );
  }

  Future<void> _loadScript() async {
    if (!mounted || _scriptLoading) return;
    _scriptLoading = true;
    _update(TurnstileStatus.loading);
    try {
      await loadTurnstileScript(timeout: const Duration(seconds: 10));
      _scriptReady = true;
    } on TurnstileException catch (error) {
      if (mounted) _onError(error);
    } finally {
      _scriptLoading = false;
    }
    _render();
  }

  void _onHostCreated(TurnstileHost host) {
    if (!mounted) {
      host.dispose();
      return;
    }
    _host?.dispose();
    _host = host;
    _render();
  }

  void _render() {
    final host = _host;
    if (!mounted || !_scriptReady || host == null) return;
    final manual = widget.options.execution == TurnstileExecution.execute;
    _update(
      manual ? TurnstileStatus.idle : TurnstileStatus.running,
    );
    try {
      host.render(
        siteKey: widget.siteKey,
        options: widget.options,
        callbacks: TurnstileCallbacks(
          onToken: _onToken,
          onError: _onError,
          onExpired: _onExpired,
          onTimeout: _onTimeout,
          onBeforeInteractive: _onBeforeInteractive,
          onAfterInteractive: _onAfterInteractive,
        ),
      );
    } on TurnstileException catch (error) {
      _onError(error);
      return;
    }
    if (manual && _controller._state == this && _controller._shouldExecute) {
      _controller.execute();
    }
  }

  void _onToken(String token) {
    _update(TurnstileStatus.solved, token: token);
    widget.onToken?.call(token);
  }

  void _onError(TurnstileException error) {
    final retries = _host != null &&
        _scriptReady &&
        error.isRetryable &&
        widget.options.retry == TurnstileRetry.auto;
    _update(
      TurnstileStatus.failed,
      error: error,
      failPending: !retries,
    );
    widget.onError?.call(error);
  }

  void _onExpired() {
    _update(TurnstileStatus.expired);
    widget.onExpired?.call();
  }

  void _onTimeout() {
    if (widget.options.refreshTimeout == TurnstileRefresh.auto) {
      _update(TurnstileStatus.running);
    } else {
      _update(
        TurnstileStatus.failed,
        error: TurnstileException.fromCode('110620'),
        failPending: true,
      );
    }
    widget.onTimeout?.call();
  }

  void _onBeforeInteractive() {
    _update(TurnstileStatus.interactive);
    widget.onBeforeInteractive?.call();
  }

  void _onAfterInteractive() {
    if (_controller.status == TurnstileStatus.interactive) {
      _update(TurnstileStatus.running);
    }
    widget.onAfterInteractive?.call();
  }

  void _onResize(Size size) {
    final height = math.max(size.height, _hiddenHeight);
    if (mounted && height != _contentHeight) {
      setState(() => _contentHeight = height);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isTurnstileSupported) return const SizedBox.shrink();

    final TurnstileOptions(:size, :appearance) = widget.options;
    final fillWidth = _fillsWidth(widget);
    // Reserves the space up front if the widget is going to be visible.
    final height = _contentHeight ??
        (appearance == TurnstileAppearance.always
            ? size.height
            : _hiddenHeight);
    final view = KeyedSubtree(
      key: ValueKey(fillWidth),
      child: buildTurnstileHostView(
        onCreated: _onHostCreated,
        onResize: _onResize,
        fillWidth: fillWidth,
      ),
    );

    if (!fillWidth) {
      return SizedBox(width: size.width, height: height, child: view);
    }
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.hasBoundedWidth ? constraints.maxWidth : size.width,
        height: height,
        child: view,
      ),
    );
  }
}
