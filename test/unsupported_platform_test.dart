@TestOn('vm')
library;

import 'package:c_turnstile/c_turnstile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final unsupported = isA<TurnstileException>().having(
    (e) => e.type,
    'type',
    TurnstileErrorType.unsupportedPlatform,
  );

  test('says that it is not supported', () async {
    expect(Turnstile.isSupported, isFalse);
    await expectLater(Turnstile.load(), throwsA(unsupported));
    await expectLater(Turnstile.getToken(siteKey: 'x'), throwsA(unsupported));
  });

  testWidgets('the widget is empty and reports an error', (tester) async {
    TurnstileException? error;
    final controller = TurnstileController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Center(
        child: TurnstileWidget(
          siteKey: 'x',
          controller: controller,
          onError: (e) => error = e,
        ),
      ),
    );
    await tester.pump();
    expect(error, unsupported);
    expect(controller.status, TurnstileStatus.failed);
    expect(tester.getSize(find.byType(TurnstileWidget)), Size.zero);
  });
}
