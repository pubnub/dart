# Coding Standards

Rules for production code under `pubnub/lib/` that go beyond Effective Dart and `dart format`. Test rules are in [sdk-test](../sdk-test/SKILL.md); dartdoc rules are in [sdk-docs](../sdk-docs/SKILL.md).

They set the target for new and changed code; existing code is migrated gradually. Do not rewrite existing code to conform unless the task is about it, and never change the behavior or signature of a public API to satisfy a rule.

## Style and tooling

- Do not add `// ignore:` or `// ignore_for_file:` comments to silence the analyzer. The one accepted suppression is `// ignore: deprecated_member_use_from_same_package` on internal uses of the SDK's own deprecated API.
- Do not add new `SCREAMING_CAPS` constants; use `lowerCamelCase`.

## Declarations and visibility

- Public API is what `lib/pubnub.dart`, `lib/crypto.dart`, `lib/logging.dart` or `lib/networking.dart` exports. Add a new consumer-facing symbol to the matching library's `show` list. Do not export a whole `src/` file without `show`. Exception: `pubnub.dart` exports `src/default.dart` whole, so every public member of `PubNub` and its mixins is consumer API.
- Mark a type or member that must be public for cross-library use but is not consumer API with `/// @nodoc`, and do not export it from a consumer library. (`FileKeysetExtension` is an existing exception: `@nodoc` but exported.)
- Do not widen the visibility of an existing declaration, and do not add a symbol to an export list, without asking first and naming it in the release entry (see [sdk-release](../sdk-release/SKILL.md)).
- Do not introduce a new `abstract class`, `interface class` or mixin unless at least two production types implement it, or a test double requires it.

## Null safety and types

- Do not introduce `!` unless a check in the same scope proves the value is non-null. Prefer promotion, `??`, or `?? (throw …)` with a `PubNubException`.
- Keep `dynamic` at the JSON boundary. `fromJson` factories expose typed fields; do not leak `dynamic` into public signatures that did not already have it.
- Represent new timetoken values with `Timetoken` or `BigInt`, never `int`: a 17-digit timetoken loses precision on the web. Parse them with `Timetoken.from`, not `int.parse` or `as int` (see [networking](modules/networking.md) for why web payloads differ).
- Write JSON mapping by hand with `fromJson` factories and `toJson` methods. No code generation (`json_serializable`, `*.g.dart`).

## Errors

- Throw only `PubNubException` subclasses from public API (hierarchy in [core](modules/core.md)).
- Validate public method arguments with `Ensure` (`pubnub/lib/src/dx/_utils/ensure.dart`) before doing any work, so invalid input fails with `InvariantException`. Mechanics and pitfalls are in [feature-layer](modules/feature-layer.md).
- When converting an error into another type, keep the original message and stack trace (`Error.throwWithStackTrace`, or the `StackTrace` parameter of `PubNubException`).
- Keep crypto failures opaque to callers ([crypto](modules/crypto.md)).

## Asynchrony

- When a future is intentionally not awaited, wrap it in `unawaited(...)` from `dart:async`. Add no new `package:pedantic` imports (`core/supervisor/fiber.dart` still uses one).
- Do not use `Future.delayed`, timers or polling to wait for state another operation will signal; complete a `Completer` or emit on a stream. Delays are only for backoff, owned by the supervisor's `RetryPolicy`.
- Close every `StreamController` you create in the owner's `cancel`, `dispose` or equivalent.

## Platforms

- Platform-neutral code imports none of the platform libraries listed in [networking](modules/networking.md). Put platform code behind the conditional-export pattern described there, using `package:web` and `dart:js_interop` on the web so dart2wasm keeps working.

## Logging and secrets

- Get a logger with `final _logger = injectLogger('pubnub.<area>')` at the top of the file, and log API parameters as a structured `LogEvent` with the matching `LogEventDetailsType`.
- Never log, or put in an exception message, a `secretKey`, `cipherKey`, `authKey`, access token or decrypted payload.

## Deprecation

- Deprecate with `@Deprecated('Use <replacement> instead. <Old API> will be removed in a future release.')`. Keep a deprecated API working until a major release removes it.
