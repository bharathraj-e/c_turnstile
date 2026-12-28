# c_turnstile

[Cloudflare Turnstile](https://developers.cloudflare.com/turnstile/) for **Flutter Web**.

- Renders Turnstile straight into the page. No WebView dependency.
- A widget, or a single `getToken()` call without any UI.
- Several widgets on one page, each with its own events.
- Shrinks to a single pixel while Turnstile has nothing to show.
- Typed options and errors.
- Works with WASM builds.

> [!NOTE]
> This package is unofficial and not affiliated with Cloudflare. It supports the web only. For Android, iOS and desktop, look at [cloudflare_turnstile](https://pub.dev/packages/cloudflare_turnstile).

## Setup

Requires Flutter 3.27 or newer.

1. Create a widget in the [Cloudflare dashboard](https://dash.cloudflare.com/?to=/:account/turnstile) and add your hostnames, including `localhost` for development.
2. Add the package:

```sh
flutter pub add c_turnstile
```

There is nothing to add to `index.html`. The script is loaded when it is first needed.

## Show the widget

```dart
import 'package:c_turnstile/c_turnstile.dart';

TurnstileWidget(
  siteKey: '1x00000000000000000000AA',
  options: const TurnstileOptions(action: 'login'),
  onToken: (token) => setState(() => _token = token),
  onExpired: () => setState(() => _token = null),
  onError: (error) => debugPrint('$error'),
)
```

## Get a token when the visitor submits

With `TurnstileExecution.execute`, the challenge waits until you ask for a token. With `TurnstileAppearance.interactionOnly`, the widget stays hidden unless the visitor has to interact.

```dart
final _turnstile = TurnstileController();

TurnstileWidget(
  siteKey: siteKey,
  controller: _turnstile,
  options: const TurnstileOptions(
    execution: TurnstileExecution.execute,
    appearance: TurnstileAppearance.interactionOnly,
  ),
)

Future<void> _submit() async {
  try {
    final token = await _turnstile.getToken();
    await api.login(email, password, turnstileToken: token);
  } on TurnstileException catch (error) {
    // Show a message. `error.type` and `error.isRetryable` tell you more.
  } finally {
    // A token is valid only once.
    if (_turnstile.isAttached) _turnstile.reset();
  }
}
```

The controller is a `ChangeNotifier`, so you can also listen to `status`, `token` and `error`. Dispose it in your `State.dispose`.

## Get a token without a widget

```dart
final token = await Turnstile.getToken(siteKey: siteKey, action: 'login');
```

This works with every type of sitekey. If the visitor has to interact, the widget appears at the bottom of the page until they are done.

## Check the token on your server

A token proves nothing until your server has checked it with the [Siteverify API](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/). Never put your secret key in the Flutter app.

## Errors

| `TurnstileErrorType` | Meaning |
| --- | --- |
| `configuration` | Wrong sitekey, hostname or options |
| `timeout` | The challenge or the interaction took too long |
| `clientEnvironment` | Wrong clock, blocked iframe |
| `challengeFailed` | Turnstile suspects a bot |
| `scriptLoad` | The script was blocked or did not load |
| `unsupportedBrowser` | Turnstile does not support the browser |
| `unsupportedPlatform` | The app is not running on the web |
| `cancelled` | The widget was removed while waiting for a token |
| `unknown` | A code this package does not know |

`TurnstileException.code` holds the [Turnstile error code](https://developers.cloudflare.com/turnstile/troubleshooting/client-side-errors/error-codes/).

## Good to know

- **Theme:** `TurnstileTheme.auto` follows the browser, not your app. To match your app, pass `light` or `dark` based on `Theme.of(context).brightness`.
- **Content Security Policy:** allow `https://challenges.cloudflare.com` in `script-src` and `frame-src`. If you use nonces, call `Turnstile.load(nonce: ...)` before showing a widget.
- **Apps that also target mobile or desktop:** the package compiles there. Check `Turnstile.isSupported` before using it.
- **Faster first challenge:** call `Turnstile.load().ignore()` in `main()`. If loading fails there, the widget tries again and reports the error.

## Testing

Cloudflare has [sitekeys for testing](https://developers.cloudflare.com/turnstile/troubleshooting/testing/) that work on any hostname:

| Sitekey | Result |
| --- | --- |
| `1x00000000000000000000AA` | Always passes, visible |
| `2x00000000000000000000AB` | Always fails, visible |
| `1x00000000000000000000BB` | Always passes, invisible |
| `2x00000000000000000000BB` | Always fails, invisible |
| `3x00000000000000000000FF` | Forces an interactive challenge |

## Moving from g_recaptcha_v3

| g_recaptcha_v3 | c_turnstile |
| --- | --- |
| `GRecaptchaV3.ready(siteKey)` | `Turnstile.load()` (optional) |
| `GRecaptchaV3.execute('login')` | `Turnstile.getToken(siteKey: siteKey, action: 'login')` |

On your server, call Siteverify instead of Google's API. Turnstile passes or fails a visitor and does not return a score.
