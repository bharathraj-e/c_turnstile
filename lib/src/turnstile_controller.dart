part of 'turnstile_widget.dart';

/// The state of a [TurnstileWidget].
enum TurnstileStatus {
  /// The script or the widget is loading, or no widget is attached.
  loading,

  /// Waiting for [TurnstileController.execute] or
  /// [TurnstileController.getToken]. Only with [TurnstileExecution.execute].
  idle,

  /// The challenge is running.
  running,

  /// The visitor has to interact.
  interactive,

  /// A token is available.
  solved,

  /// The token has expired.
  expired,

  /// The challenge failed. See [TurnstileController.error].
  ///
  /// With [TurnstileRetry.auto], Turnstile may still be retrying.
  failed,
}

/// Controls a [TurnstileWidget] and notifies listeners when its state changes.
///
/// A controller controls one widget at a time: the last one it was given to.
/// Dispose it when you no longer need it.
class TurnstileController extends ChangeNotifier {
  _TurnstileWidgetState? _state;
  TurnstileStatus _status = TurnstileStatus.loading;
  String? _token;
  TurnstileException? _error;
  Completer<String>? _pending;
  bool _executeWhenReady = false;

  /// The current state.
  TurnstileStatus get status => _status;

  /// The current token, or `null` if there is none or it has expired.
  String? get token => _token;

  /// The last error. Set only while [status] is [TurnstileStatus.failed].
  TurnstileException? get error => _error;

  /// Whether the controller is attached to a widget.
  bool get isAttached => _state != null;

  /// Returns the current token, or waits for the next one.
  ///
  /// Starts the challenge if it is not running yet. After sending a token to
  /// your server call [reset], because a token is valid only once.
  ///
  /// Throws a [TurnstileException] if the challenge fails and Turnstile does
  /// not retry, if [timeout] passes, or if the widget is removed.
  Future<String> getToken({Duration? timeout}) {
    final state = _requireState();
    if (_token case final token?) return Future.value(token);

    final pending = _pending ??= Completer<String>();
    switch (_status) {
      case TurnstileStatus.loading || TurnstileStatus.idle:
        execute();
      case TurnstileStatus.expired
          when state.widget.options.refreshExpired == TurnstileRefresh.auto:
        break;
      case TurnstileStatus.expired || TurnstileStatus.failed:
        execute();
      case TurnstileStatus.running ||
            TurnstileStatus.interactive ||
            TurnstileStatus.solved:
        break;
    }

    if (timeout == null) return pending.future;
    return pending.future.timeout(
      timeout,
      onTimeout: () => throw _error ??
          const TurnstileException(
            TurnstileErrorType.timeout,
            'No token was received in time.',
            isRetryable: true,
          ),
    );
  }

  /// Starts the challenge.
  ///
  /// Needed only with [TurnstileExecution.execute]. Does nothing while a
  /// challenge is running, and starts a new one if the last one is finished.
  void execute() {
    final state = _requireState();
    final manual = state.widget.options.execution == TurnstileExecution.execute;
    switch (_status) {
      case TurnstileStatus.loading:
        _executeWhenReady = manual;
      case TurnstileStatus.idle:
        _executeWhenReady = false;
        _update(TurnstileStatus.running);
        state._host!.execute();
      case TurnstileStatus.running || TurnstileStatus.interactive:
        break;
      case TurnstileStatus.solved ||
            TurnstileStatus.expired ||
            TurnstileStatus.failed:
        reset();
        // Without manual execution, resetting already starts the challenge.
        if (manual) execute();
    }
  }

  /// Discards the token and starts over.
  ///
  /// With [TurnstileExecution.execute], the challenge does not run until
  /// [execute] or [getToken] is called.
  void reset() {
    final state = _requireState();
    if (_status == TurnstileStatus.loading) return;
    if (!state._scriptReady) {
      unawaited(state._loadScript());
      return;
    }
    final host = state._host;
    if (host == null || !host.isRendered) {
      state._render();
      return;
    }
    final manual = state.widget.options.execution == TurnstileExecution.execute;
    _update(manual ? TurnstileStatus.idle : TurnstileStatus.running);
    host.reset();
  }

  _TurnstileWidgetState _requireState() =>
      _state ??
      (throw StateError(
        'This TurnstileController is not attached to a TurnstileWidget.',
      ));

  void _attach(_TurnstileWidgetState state) {
    // The old widget may still be around if the controller moves to another
    // place in the tree.
    if (_state case final old?) _detach(old);
    _state = state;
  }

  /// Does not notify listeners, because the tree is locked at this point.
  void _detach(_TurnstileWidgetState state) {
    if (_state != state) return;
    _state = null;
    _status = TurnstileStatus.loading;
    _token = null;
    _error = null;
    _executeWhenReady = false;
    _takePending()?.completeError(
      const TurnstileException(
        TurnstileErrorType.cancelled,
        'The Turnstile widget was removed.',
      ),
    );
  }

  /// Whether a challenge was requested before the widget was rendered, or before
  /// it was rendered again with other options.
  bool get _shouldExecute => _executeWhenReady || _pending != null;

  /// Does not notify listeners, because this runs during a build. They hear
  /// about it when the new view is rendered.
  void _waitForView() {
    _status = TurnstileStatus.loading;
    _token = null;
    _error = null;
  }

  void _update(
    TurnstileStatus status, {
    String? token,
    TurnstileException? error,
    bool failPending = false,
  }) {
    _status = status;
    _token = token;
    _error = error;
    if (token != null) {
      _takePending()?.complete(token);
    } else if (error != null && failPending) {
      _takePending()?.completeError(error);
    }
    notifyListeners();
  }

  Completer<String>? _takePending() {
    final pending = _pending;
    _pending = null;
    return pending;
  }
}
