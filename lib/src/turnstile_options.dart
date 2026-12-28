import 'package:flutter/foundation.dart';

/// Color theme of the widget.
enum TurnstileTheme {
  /// Follows the visitor's browser preference, not your app's theme.
  auto,

  /// Light theme.
  light,

  /// Dark theme.
  dark,
}

/// Size of the widget.
enum TurnstileSize {
  /// 300 x 65.
  normal(300, 65),

  /// Fills the available width, at least 300 wide and 65 high.
  flexible(300, 65),

  /// 150 x 140.
  compact(150, 140);

  const TurnstileSize(this.width, this.height);

  /// Width in logical pixels. For [flexible], the minimum width.
  final double width;

  /// Height in logical pixels.
  final double height;
}

/// When the widget is visible.
///
/// Has no effect on sitekeys of the Invisible type, which are never shown.
enum TurnstileAppearance {
  /// Always visible.
  always('always'),

  /// Visible once the challenge has started.
  execute('execute'),

  /// Visible only if the visitor has to interact.
  interactionOnly('interaction-only');

  const TurnstileAppearance(this._value);
  final String _value;
}

/// When the challenge runs.
enum TurnstileExecution {
  /// As soon as the widget is rendered.
  render,

  /// When `TurnstileController.execute` or `TurnstileController.getToken` is
  /// called.
  execute,
}

/// Whether Turnstile retries by itself after a failure.
enum TurnstileRetry {
  /// Retries automatically.
  auto,

  /// Never retries. Call `TurnstileController.reset` to try again.
  never,
}

/// What happens when a token expires or an interactive challenge times out.
enum TurnstileRefresh {
  /// Starts a new challenge automatically.
  auto,

  /// Asks the visitor to refresh.
  manual,

  /// Does nothing. Call `TurnstileController.reset` to start over.
  never,
}

/// Settings for a Turnstile widget.
///
/// See https://developers.cloudflare.com/turnstile/get-started/client-side-rendering/widget-configurations/
@immutable
class TurnstileOptions {
  /// Creates options. The defaults are the same as Turnstile's own.
  const TurnstileOptions({
    this.action,
    this.cData,
    this.theme = TurnstileTheme.auto,
    this.size = TurnstileSize.normal,
    this.language = 'auto',
    this.appearance = TurnstileAppearance.always,
    this.execution = TurnstileExecution.render,
    this.retry = TurnstileRetry.auto,
    this.retryInterval = const Duration(seconds: 8),
    this.refreshExpired = TurnstileRefresh.auto,
    this.refreshTimeout = TurnstileRefresh.auto,
    this.tabIndex = 0,
    this.feedbackEnabled = true,
    this.showPrivacyLink = true,
    this.showHelpLink = true,
  });

  /// Tells widgets that share a sitekey apart in analytics, and is returned by
  /// Siteverify. Up to 32 letters, digits, `_` or `-`.
  final String? action;

  /// Data returned to your server by Siteverify. Up to 255 letters, digits, `_`
  /// or `-`.
  final String? cData;

  /// Color theme.
  final TurnstileTheme theme;

  /// Widget size.
  final TurnstileSize size;

  /// `auto`, a language code such as `en`, or a language and region such as
  /// `en-US`.
  final String language;

  /// When the widget is visible.
  final TurnstileAppearance appearance;

  /// When the challenge runs.
  final TurnstileExecution execution;

  /// Whether Turnstile retries after a failure.
  final TurnstileRetry retry;

  /// Time between automatic retries. Must be positive and under 15 minutes.
  final Duration retryInterval;

  /// What to do when a token expires, five minutes after it was issued.
  final TurnstileRefresh refreshExpired;

  /// What to do when the visitor does not complete an interactive challenge in
  /// time.
  final TurnstileRefresh refreshTimeout;

  /// The `tabindex` of the Turnstile iframe.
  final int tabIndex;

  /// Whether Cloudflare may collect visitor feedback when the widget fails.
  final bool feedbackEnabled;

  /// Whether unbranded (Enterprise) widgets show the privacy link.
  final bool showPrivacyLink;

  /// Whether unbranded (Enterprise) widgets show the help link.
  final bool showHelpLink;

  /// Throws an [ArgumentError] if Turnstile would reject these options.
  void validate() {
    _checkPayload(action, 32, 'action');
    _checkPayload(cData, 255, 'cData');
    final ms = retryInterval.inMilliseconds;
    if (ms <= 0 || ms >= 900000) {
      throw ArgumentError.value(
        retryInterval,
        'retryInterval',
        'Must be positive and under 15 minutes',
      );
    }
  }

  static final _payload = RegExp(r'^[A-Za-z0-9_-]*$');

  static void _checkPayload(String? value, int maxLength, String name) {
    if (value == null) return;
    if (value.length > maxLength || !_payload.hasMatch(value)) {
      throw ArgumentError.value(
        value,
        name,
        'Must be at most $maxLength letters, digits, "_" or "-"',
      );
    }
  }

  /// The parameters passed to `turnstile.render()`, without the callbacks.
  Map<String, Object> toRenderParameters() => {
        if (action case final action?) 'action': action,
        if (cData case final cData?) 'cData': cData,
        'theme': theme.name,
        'size': size.name,
        'language': language,
        'appearance': appearance._value,
        'execution': execution.name,
        'retry': retry.name,
        'retry-interval': retryInterval.inMilliseconds,
        'refresh-expired': refreshExpired.name,
        'refresh-timeout': refreshTimeout.name,
        'tabindex': tabIndex,
        'feedback-enabled': feedbackEnabled,
        // Only unbranded widgets know these, so send them only when changed.
        if (!showPrivacyLink) 'offlabel-show-privacy': false,
        if (!showHelpLink) 'offlabel-show-help': false,
        // The hidden form input is of no use in a Flutter app.
        'response-field': false,
      };

  @override
  bool operator ==(Object other) =>
      other is TurnstileOptions &&
      mapEquals(other.toRenderParameters(), toRenderParameters());

  @override
  int get hashCode => Object.hashAll(toRenderParameters().values);
}
