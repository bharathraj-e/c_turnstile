/// The broad reason a Turnstile challenge failed.
enum TurnstileErrorType {
  /// The sitekey, hostname or another setting is wrong. Fix it in your code or
  /// in the Cloudflare dashboard.
  configuration,

  /// The challenge, or the visitor's interaction with it, took too long.
  timeout,

  /// Something on the visitor's side got in the way, such as a wrong clock or a
  /// blocked iframe.
  clientEnvironment,

  /// Turnstile suspects a bot.
  challengeFailed,

  /// The Turnstile script could not be loaded.
  scriptLoad,

  /// Turnstile does not support the visitor's browser.
  unsupportedBrowser,

  /// The app is not running on the web.
  unsupportedPlatform,

  /// The widget was removed before a token was available.
  cancelled,

  /// Turnstile reported a code this package does not know.
  unknown,
}

/// An error reported by Turnstile or by this package.
class TurnstileException implements Exception {
  /// Creates an exception.
  const TurnstileException(
    this.type,
    this.message, {
    this.code,
    this.isRetryable = false,
  });

  /// Maps a Turnstile client-side error [code] to an exception.
  ///
  /// See https://developers.cloudflare.com/turnstile/troubleshooting/client-side-errors/error-codes/
  factory TurnstileException.fromCode(String code) {
    TurnstileException make(
      TurnstileErrorType type,
      String message, {
      bool retry = false,
    }) =>
        TurnstileException(type, message, code: code, isRetryable: retry);

    const configuration = TurnstileErrorType.configuration;
    return switch (code) {
      '110100' || '400020' => make(configuration, 'Invalid sitekey.'),
      '110110' => make(configuration, 'Sitekey not found.'),
      '110200' => make(
          configuration,
          'Domain not authorized. Add this hostname to the widget in the '
          'Cloudflare dashboard.',
        ),
      '400021' => make(configuration, 'Sitekey and domain do not match.'),
      '400070' => make(configuration, 'Sitekey is disabled.'),
      '110600' => make(
          TurnstileErrorType.timeout,
          'Challenge timed out.',
          retry: true,
        ),
      '110620' => make(
          TurnstileErrorType.timeout,
          'Interaction timed out.',
          retry: true,
        ),
      '200100' => make(
          TurnstileErrorType.clientEnvironment,
          "The visitor's clock is wrong, or the challenge was cached.",
        ),
      '200500' => make(
          TurnstileErrorType.clientEnvironment,
          'The Turnstile iframe could not load. '
          'Check that challenges.cloudflare.com is not blocked.',
          retry: true,
        ),
      _ when code.startsWith('300') || code.startsWith('600') => make(
          TurnstileErrorType.challengeFailed,
          'Challenge failed.',
          retry: true,
        ),
      // Turnstile keeps retrying on codes it does not document, so do not
      // treat them as final.
      _ => make(
          TurnstileErrorType.unknown,
          'Unknown Turnstile error.',
          retry: true,
        ),
    };
  }

  /// The broad reason for the failure.
  final TurnstileErrorType type;

  /// A description for developers. Not meant to be shown to visitors.
  final String message;

  /// The Turnstile error code, if Turnstile reported one.
  final String? code;

  /// Whether trying again could succeed.
  final bool isRetryable;

  @override
  String toString() {
    final suffix = code == null ? '' : ' (code $code)';
    return 'TurnstileException.${type.name}: $message$suffix';
  }
}
