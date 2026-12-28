import 'dart:async';

import 'platform/platform.dart';
import 'turnstile_exception.dart';
import 'turnstile_options.dart';

/// Script loading and tokens without a widget.
abstract final class Turnstile {
  /// Whether Turnstile can run on this platform. `true` only on the web.
  static bool get isSupported => isTurnstileSupported;

  /// Loads the Turnstile script.
  ///
  /// This is optional, since widgets and [getToken] load it when needed. Call
  /// it early to have the first challenge ready sooner, or to pass the [nonce]
  /// that your Content Security Policy requires.
  ///
  /// If the page already has a Turnstile script tag, that one is used.
  ///
  /// Throws a [TurnstileException] if the script cannot be loaded.
  static Future<void> load({
    String? nonce,
    Duration timeout = const Duration(seconds: 10),
  }) =>
      loadTurnstileScript(nonce: nonce, timeout: timeout);

  /// Runs a challenge and returns a new token, without a widget in your UI.
  ///
  /// Works with every type of sitekey. Most visitors see nothing. If Turnstile
  /// needs the visitor to interact, the widget appears at the bottom of the
  /// page until they are done.
  ///
  /// [timeout] does not include the time the visitor spends interacting.
  ///
  /// Throws a [TurnstileException] if no token could be obtained.
  static Future<String> getToken({
    required String siteKey,
    String? action,
    String? cData,
    TurnstileTheme theme = TurnstileTheme.auto,
    String language = 'auto',
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final options = TurnstileOptions(
      action: action,
      cData: cData,
      theme: theme,
      language: language,
      appearance: TurnstileAppearance.interactionOnly,
      refreshTimeout: TurnstileRefresh.never,
    )..validate();

    await load();

    final host = createOverlayTurnstileHost();
    final result = Completer<String>();
    TurnstileException? lastError;
    Timer? timer;

    void fail(TurnstileException error) {
      if (!result.isCompleted) result.completeError(error);
    }

    void startTimer() {
      timer?.cancel();
      timer = Timer(
        timeout,
        () => fail(
          lastError ??
              const TurnstileException(
                TurnstileErrorType.timeout,
                'No token was received in time.',
                isRetryable: true,
              ),
        ),
      );
    }

    startTimer();
    try {
      host.render(
        siteKey: siteKey,
        options: options,
        callbacks: TurnstileCallbacks(
          onToken: (token) {
            if (!result.isCompleted) result.complete(token);
          },
          onError: (error) {
            lastError = error;
            // Turnstile retries the others by itself until the timeout.
            if (!error.isRetryable) fail(error);
          },
          onExpired: () {},
          onTimeout: () => fail(TurnstileException.fromCode('110620')),
          onBeforeInteractive: () => timer?.cancel(),
          onAfterInteractive: startTimer,
        ),
      );
      return await result.future;
    } finally {
      timer?.cancel();
      host.dispose();
    }
  }
}
