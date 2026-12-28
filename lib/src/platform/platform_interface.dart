// Internal: not exported by the package.
// ignore_for_file: public_member_api_docs

import '../turnstile_exception.dart';
import '../turnstile_options.dart';

/// Receives the events of one rendered widget.
class TurnstileCallbacks {
  const TurnstileCallbacks({
    required this.onToken,
    required this.onError,
    required this.onExpired,
    required this.onTimeout,
    required this.onBeforeInteractive,
    required this.onAfterInteractive,
  });

  final void Function(String token) onToken;
  final void Function(TurnstileException error) onError;
  final void Function() onExpired;
  final void Function() onTimeout;
  final void Function() onBeforeInteractive;
  final void Function() onAfterInteractive;
}

/// A DOM element that holds at most one Turnstile widget.
abstract interface class TurnstileHost {
  /// Whether a widget is currently rendered.
  bool get isRendered;

  /// Renders the widget, replacing the one rendered before, if any.
  ///
  /// Throws a [TurnstileException] if Turnstile rejects the parameters.
  void render({
    required String siteKey,
    required TurnstileOptions options,
    required TurnstileCallbacks callbacks,
  });

  void execute();

  void reset();

  /// Removes the widget. No callback runs after this.
  void dispose();
}
