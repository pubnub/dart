---
name: sdk-architecture
description: Maps the PubNub Dart SDK implementation under pubnub/lib/src (defaultFlow request pipeline, subscribe loop, CryptoModule and the PNED header, NetworkingModule and stub/io/web conditional exports, DataSync, Keyset.settings, supervisor retry) and routes to one module guide per area plus the production coding standards. Use before changing, debugging, reviewing or planning code in pubnub/lib/.
---

# sdk-architecture

Load only the module guide for the area you touch. For lifecycle changes (subscribe, deregistration, reconnect), read subscribe and networking together. Paths in module guides are relative to `pubnub/lib/src/` unless they start with `pubnub/`.

| Area | Read when the change touches | Guide |
| --- | --- | --- |
| Core | keysets, `Core`, `Parameters` / `Result`, exceptions, supervisor, logging, retry policy | [core](modules/core.md) |
| Feature layer (dx) | REST endpoints, `XParams` / `XResult`, `defaultFlow`, `Ensure`, error mapping, Files, PAM, Objects, History | [feature-layer](modules/feature-layer.md) |
| DataSync | `pubnub.dataSync`, entities, relationships, users, channels, memberships, DataSync events | [feature-layer](modules/feature-layer.md) **and** [datasync](modules/datasync.md) |
| Subscribe | the subscribe loop, `Subscription`, typed events, projections, presence on subscribe | [subscribe](modules/subscribe.md) |
| Crypto | `CryptoModule`, cryptors, the `PNED` header, encrypted files | [crypto](modules/crypto.md) |
| Networking and parser | `NetworkingModule`, request handlers, HTTP/2, platform-conditional code, JSON and BigInt parsing | [networking](modules/networking.md) |

## Request pipeline

A feature method validates arguments with `Ensure`, resolves the keyset, and builds `XParams`. `XParams.toRequest()` returns a `Request` with no host. `defaultFlow` wraps the call in a `Fiber`, adds `uuid`, `auth` and the v2 signature, and sends it through the networking module. The response is decoded by the parser and passed to `XResult.fromJson`. Failures are mapped to `PubNubException` subclasses by `pubnub/lib/src/dx/_utils/exceptions.dart`.

Subscribe is the exception: it does not use `defaultFlow`, and one long-poll loop per keyset feeds every `Subscription`.

## Platform boundaries

- Platform code sits behind a conditional export whose variants end in `stub`, `io` and `web`, sometimes with a prefix (`parser/big_int_json_{stub,io,web}.dart`). Every variant exposes the same names. The forbidden-import list and the pattern are in [networking](modules/networking.md).
- The SDK runs on the Dart VM, on the web (dart2js and dart2wasm), and inside Flutter apps. A web-affecting change needs the browser suite, not just the VM tests.

## Public surface

Consumers import `package:pubnub/pubnub.dart`, `crypto.dart`, `logging.dart` or `networking.dart`. Public API is their `show` lists plus every public member of `PubNub` and its mixins: `pubnub.dart` exports `src/default.dart` whole, so a public method added to a `PubNub` mixin is consumer API. `package:pubnub/core.dart` is an internal `@nodoc` barrel.

## Before editing lib/

Read [coding-standards](coding-standards.md).
