# Networking and platform guide

`networking/` is the default `INetworkingModule`. On the Dart VM and in Flutter mobile and desktop apps it uses `dart:io` (HTTP/1.1, plus HTTP/2 through `package:http2`). In the browser it uses `XMLHttpRequest` through `package:web` and `dart:js_interop`. This guide is also the **single owner** of the repository's rules for platform-conditional code, which `parser/` follows as well.

## Key files

| File | Contents |
| --- | --- |
| `networking/networking.dart` | `NetworkingModule({retryPolicy, origin, ssl, enableHttp2})`: origin (default `https://ps.pndsn.com` with `pnsdk=PubNub-Dart/<version>`), a `Pool(10)` cap on concurrent requests, `register` (installs the supervisor diagnostic and strategy), and `dispose()`. |
| `networking/request_handler/request_handler.dart` | Conditional export of `stub.dart`, `io.dart`, or `web.dart`. |
| `networking/request_handler/io.dart` | `dart:io` handler. `_shouldUseHttp2` picks HTTP/2 only for `https`, with `enableHttp2` on, no injected client, and no proxy. `disposeTransport`. |
| `networking/request_handler/io_connection_manager.dart` | `Http2ConnectionManager`: one per module, held in an `Expando`, with fallback to HTTP/1.1 when ALPN negotiation fails. |
| `networking/request_handler/web.dart` | Browser handler on `package:web` `XMLHttpRequest`. |
| `networking/response/`, `networking/meta/diagnostics/` | Platform-specific response wrappers and network-failure diagnostics, using the same conditional-export pattern. |
| `networking/meta/strategy.dart` | `NetworkingStrategy`. Retry rules and traps are in [core](core.md#supervisor-and-retry). |
| `networking/utils.dart` | `isHeaderForbidden` only. |
| `core/net/request_handler.dart` | `IRequestHandler.prepareUri`, a concrete method that joins the request URI with the origin. |
| `parser/big_int_json.dart` | Conditional export of `quoteBigIntegers` (`big_int_json_{stub,io,web}.dart`). See [Big integers on the web](#big-integers-on-the-web). |

## Platform-conditional code

The only accepted pattern is a conditional **export** with three variants. File names end in `stub`, `io` and `web` and may carry a prefix (`parser/big_int_json_stub.dart`, …):

```dart
export 'stub.dart'
    if (dart.library.io) 'io.dart'
    if (dart.library.js_interop) 'web.dart';
```

- The stub variant declares the same top-level API and throws, or does nothing. It exists only so that analysis has a default.
- The `io` variant may import `dart:io` and `package:http2`. The `web` variant may import `dart:js_interop` and `package:web`. A helper that only one variant imports, such as `networking/request_handler/io_connection_manager.dart`, follows that variant's rules.
- **Platform-neutral code (every other file in the package) must not import** `dart:io`, `dart:html`, `dart:js`, `dart:js_util`, `dart:js_interop`, `package:js` or `package:web`. Other guides and skills link here instead of repeating this list.
- Never use `dart:html`, `dart:js`, `dart:js_util` or `package:js`, not even in a `web` variant. They break dart2wasm compilation.
- Every variant must expose the same names and signatures. When you add a member to one, add it to all three.
- After changing any variant, run `.scripts/agent-check.sh --changed` and the browser suite listed in `AGENTS.md`.

## Big integers on the web

- On the web, `quoteBigIntegers` (`parser/big_int_json_web.dart`) rewrites **every** bare JSON integer with 16 or more digits into a string before decoding. That includes user message payloads and custom fields, not only timetokens. On the VM (`big_int_json_io.dart`) the input is unchanged, so the same field decodes as `int` on the VM and as `String` on the web.
- For timetoken-like fields in `fromJson`, use `Timetoken.from(value)` (`core/timetoken.dart`), which accepts both. Never use `int.parse` or `as int` on such fields.
- Integers above 2^53 lose precision as JavaScript numbers. This is why timetokens are `Timetoken` (wraps `BigInt`).

## Invariants

- `Request.uri` has no host when it leaves the feature layer. `IRequestHandler.prepareUri` joins it with `getOrigin()`. When the request URI has a host, the origin's query (`pnsdk`) is not merged in. Do not hard-code hosts in features. The only exception is the Files upload URL returned by the service, which arrives fully qualified.
- `PubNub.dispose()` must keep calling `NetworkingModule.dispose()`, which closes pooled HTTP/2 connections. `INetworkingModule` declares no `dispose`, so `PubNub.dispose()` type-checks for `NetworkingModule`; a custom networking module is not disposed. Do not add `dispose` to the interface ([core](core.md#invariants)).
- Browsers reject certain request headers. `isHeaderForbidden` (`networking/utils.dart`) lists them, and `networking/request_handler/web.dart` skips them; do not rely on such a header reaching the server from the web.
- Per-request timeouts come from `RequestType` (`core/net/request_type.dart`). Subscribe uses a 300-second long-poll timeout; do not shorten it in the handler.
- Logging rules for secrets are in [coding-standards](../coding-standards.md).

## Testing

- Unit tests replace this module with `FakeNetworkingModule` (`pubnub/test/unit/net/fake_net.dart`). `pubnub/test/unit/net/http2_headers_test.dart` covers HTTP/2 header handling and is `@TestOn('vm')`.
- Platform checks: `pubnub/test/integration/networking/` (`networking_test.dart`, `http2_test.dart`, VM), and `pubnub/test/integration/web_compatibility_test.dart` (`@TestOn('browser')`), run through `.scripts/agent-test.sh web`.
