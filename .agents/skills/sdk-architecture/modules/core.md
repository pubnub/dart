# Core module guide

`core/` holds the platform-neutral contracts that every other module builds on. It has no feature logic and no platform code. Most `src/` files reach it through `import 'package:pubnub/core.dart'`, a `@nodoc` barrel that re-exports these files without `show`. Some files use relative imports, and the barrel does not export `core/user_id.dart`. For what counts as consumer API, see [coding-standards](../coding-standards.md).

## Key files

| File | Contents |
| --- | --- |
| `core/core.dart` | `Core`: `keysets`, `networking`, `parser`, `crypto`, `supervisor`, `Core.version` (release-managed). |
| `core/keyset/keyset.dart`, `core/keyset/store.dart` | `Keyset` (keys, `userId`, `uuid` (only the constructor parameter is deprecated), deprecated `cipherKey`, extension `settings`) and `KeysetStore` (named keysets plus default). |
| `core/endpoint.dart` | `Parameters` (`toRequest()`) and `Result`, the base types of every endpoint. |
| `core/net/` | `INetworkingModule`, `IRequestHandler` (including `prepareUri`), `Request` (`Request.get/post/put/patch/delete/subscribe/file`), `RequestType` with per-type timeouts, `IResponse`, request exceptions (`RequestFailureException`, `RequestTimeoutException`, …). |
| `core/parser.dart` | `IParserModule` and `ParserException`. |
| `core/crypto/` | `ICryptoModule`, `ICryptor`, `EncryptedData`, `CryptoException`, `CipherKey`. |
| `core/supervisor/` | `SupervisorModule`, `Fiber`, `Diagnostic`, `Strategy`, `Resolution`, `Signals`, `NetworkIsUpEvent` / `NetworkIsDownEvent`. |
| `core/policies/retry_policy.dart` | `RetryPolicy` with `linear`, `exponential`, and `none`. |
| `core/logging/logging.dart` | `ILogger`, `injectLogger`, `provideLogger`, `globalLoggerRegistry`, `Level`, `LogEvent`, `LogEventDetailsType`. |
| `core/exceptions.dart` | `PubNubException` and its core subclasses. |
| `core/message/`, `core/timetoken.dart`, `core/uuid.dart`, `core/user_id.dart` | `BaseMessage`, `MessageType`, `Timetoken` (wraps `BigInt`; parse JSON values with `Timetoken.from`), `UUID`, `UserId`. |

## How it fits

- `Core`'s constructor adds the default keyset, then calls `register(core)` on the networking, parser, and crypto modules. Modules use `register` to keep a reference to `Core` and, for networking, to install supervisor diagnostics and strategies.
- `PubNub` (`pubnub/lib/src/default.dart`) extends `Core`, chooses the default module implementations, and mixes in the feature layer from `dx/`.
- Keyset resolution in every API: an explicit `keyset` argument wins, then `keysets[using]`, then the default keyset; otherwise `KeysetStore` throws `KeysetException`.

## Keyset extension settings

`Keyset.settings` stores feature state under `#`-prefixed keys. Features expose them through extensions instead of adding fields to `Keyset`:

- `#token`: `PamKeysetExtension` (`dx/pam/extensions/keyset.dart`).
- `#filterExpression`, `#heartbeatInterval`: `subscribe/extensions/keyset.dart`.
- `#fileMessagePublishRetryLimit`: `dx/files/extensions/keyset.dart`.

Add new per-keyset feature state the same way. Do not add fields to `Keyset` for one feature.

## Supervisor and retry

- `Fiber` wraps one request. `Fiber.run` executes the action. On an `Exception` it asks `SupervisorModule.runDiagnostics` to classify it, then `runStrategies` for a list of `Resolution`s (`fail`, `delay`, `retry`, `networkStatus`). A Dart `Error` fails immediately and is never retried.
- `NetworkingModule.register` installs the only diagnostics and strategy (`networking/meta/`). The strategy retries **subscribe requests only**, following the configured `RetryPolicy`. Every other request fails on its first error. The one exception is `FileDx.sendFile`, which has its own loop to retry the file-message publish (`dx/files/files.dart`, `fileMessagePublishRetryLimit`).
- Retry traps:
  - `NetworkingModule(retryPolicy: null)` still falls back to `RetryPolicy.exponential()` (`networking/networking.dart`). To disable retries, pass `RetryPolicy.none()`.
  - The `maxRetries` check is skipped for `TimeoutDiagnostic` (`networking/meta/strategy.dart`), so subscribe timeouts are retried without limit.
  - The doc comment on `RetryPolicy.maxRetries` says "non-subscribe calls". That is the reverse of the actual behavior.
  - `register()` captures the policy in `NetworkingStrategy`, so assigning `networking.retryPolicy` afterwards has no effect.
  - Defaults: exponential, 6 retries, 150 s maximum delay. Linear: 10 retries, 60 s maximum.
- `Signals` broadcasts `networkIsUp`, `networkIsDown`, and `networkIsConnected`. The subscribe loop re-issues its request on `networkIsConnected` (see [subscribe](subscribe.md)).

## Exceptions

- `core/exceptions.dart`: `PubNubException(message, [stackTrace])`, plus `KeysetException`, `MethodDisabledException`, `InvalidArgumentsException`, `UnknownException`, `MalformedResponseException`, `NotImplementedException`, `PublishException`, `MaximumRetriesException`, `ForbiddenException(service, reason)`, `DataSyncException`.
- Elsewhere: `ParserException` (`core/parser.dart`), `CryptoException` (`core/crypto/crypto.dart`), request exceptions (`core/net/exceptions.dart`), `InvariantException` (`dx/_utils/ensure.dart`), `FileValidationException` (`dx/_utils/file_validation.dart`).
- HTTP error bodies are mapped to these types in `dx/_utils/exceptions.dart` (see [feature-layer](feature-layer.md)).

## Logging

- Each file declares `final _logger = injectLogger('pubnub.<area>')`, which returns a `LazyLogger`. It resolves on use: the logger provided to the current `Zone` by `provideLogger`, then the **first** `globalLoggerRegistry` entry whose key starts with `pubnub-` (`core/logging/logging.dart`, `_getGlobalPubNubLogger`), then a no-op `DummyLogger`. Registry entries are set up by per-instance `LoggingConfiguration`. With several `PubNub` instances, instance B's logs can go to instance A's logger.
- `Level` values are plain `int`s and are not ordered by verbosity: `fine` is 500 while `verbose` is 320. Compare against named levels; do not assume a numeric order.
- Log API parameters as `LogEvent(message:, details:, detailsType: LogEventDetailsType.apiParametersInfo)`.

## Invariants

- No platform imports in this directory (the list is in [networking](networking.md#platform-conditional-code)).
- Adding an abstract member to `INetworkingModule`, `IParserModule`, `ICryptoModule`, or `ICryptor` breaks consumers who implement them. Treat it as a breaking change. These interfaces are reachable only through `package:pubnub/core.dart`, not through a consumer `show` list, but consumers implement them all the same.
- Adding a subclass to `PubNubException` is additive. Changing which exception an existing failure throws is a behavior change that must be noted in the PR.
