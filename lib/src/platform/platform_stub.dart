// Internal: not exported by the package.
// ignore_for_file: public_member_api_docs

import 'package:flutter/widgets.dart';

import '../turnstile_exception.dart';
import 'platform_interface.dart';

const _unsupported = TurnstileException(
  TurnstileErrorType.unsupportedPlatform,
  'c_turnstile only works on the web.',
);

const bool isTurnstileSupported = false;

Future<void> loadTurnstileScript({
  String? nonce,
  required Duration timeout,
}) async =>
    throw _unsupported;

Widget buildTurnstileHostView({
  required void Function(TurnstileHost host) onCreated,
  required void Function(Size size) onResize,
  required bool fillWidth,
}) =>
    const SizedBox.shrink();

TurnstileHost createOverlayTurnstileHost() => throw _unsupported;
