import 'package:c_turnstile/c_turnstile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TurnstileOptions', () {
    test('uses the parameter names and values Turnstile expects', () {
      const options = TurnstileOptions(
        action: 'login',
        cData: 'user-1',
        theme: TurnstileTheme.dark,
        size: TurnstileSize.flexible,
        language: 'en-US',
        appearance: TurnstileAppearance.interactionOnly,
        execution: TurnstileExecution.execute,
        retry: TurnstileRetry.never,
        retryInterval: Duration(seconds: 2),
        refreshExpired: TurnstileRefresh.manual,
        refreshTimeout: TurnstileRefresh.never,
        tabIndex: 3,
        feedbackEnabled: false,
        showPrivacyLink: false,
        showHelpLink: false,
      );
      expect(options.toRenderParameters(), {
        'action': 'login',
        'cData': 'user-1',
        'theme': 'dark',
        'size': 'flexible',
        'language': 'en-US',
        'appearance': 'interaction-only',
        'execution': 'execute',
        'retry': 'never',
        'retry-interval': 2000,
        'refresh-expired': 'manual',
        'refresh-timeout': 'never',
        'tabindex': 3,
        'feedback-enabled': false,
        'offlabel-show-privacy': false,
        'offlabel-show-help': false,
        'response-field': false,
      });
    });

    test('leaves out what is not set', () {
      expect(
        const TurnstileOptions().toRenderParameters().keys,
        isNot(anyOf(
          contains('action'),
          contains('cData'),
          contains('offlabel-show-help'),
        )),
      );
    });

    test('has value equality', () {
      TurnstileOptions make(String action) => TurnstileOptions(action: action);
      expect(make('a'), make('a'));
      expect(make('a').hashCode, make('a').hashCode);
      expect(make('a'), isNot(make('b')));
    });

    test('accepts valid payloads', () {
      TurnstileOptions(action: 'a' * 32, cData: 'b_-1' * 63).validate();
    });

    for (final (name, options) in [
      ('long action', TurnstileOptions(action: 'a' * 33)),
      ('action with a space', const TurnstileOptions(action: 'log in')),
      ('long cData', TurnstileOptions(cData: 'a' * 256)),
      (
        'zero retry interval',
        const TurnstileOptions(retryInterval: Duration.zero)
      ),
      (
        'retry interval of 15 minutes',
        const TurnstileOptions(retryInterval: Duration(minutes: 15)),
      ),
    ]) {
      test(
          'rejects $name', () => expect(options.validate, throwsArgumentError));
    }
  });

  group('TurnstileException.fromCode', () {
    for (final (code, type, retryable) in [
      ('110100', TurnstileErrorType.configuration, false),
      ('110200', TurnstileErrorType.configuration, false),
      ('110620', TurnstileErrorType.timeout, true),
      ('200100', TurnstileErrorType.clientEnvironment, false),
      ('200500', TurnstileErrorType.clientEnvironment, true),
      ('300030', TurnstileErrorType.challengeFailed, true),
      ('600010', TurnstileErrorType.challengeFailed, true),
      ('999999', TurnstileErrorType.unknown, true),
    ]) {
      test(code, () {
        final error = TurnstileException.fromCode(code);
        expect(error.type, type);
        expect(error.isRetryable, retryable);
        expect(error.code, code);
      });
    }
  });
}
