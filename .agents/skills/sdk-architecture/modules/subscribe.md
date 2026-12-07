# Subscribe guide

`subscribe/` delivers real-time data. One long-poll subscribe loop per keyset feeds every `Subscription` created for that keyset. Each subscription filters the shared stream down to its own channels and exposes typed event streams.

There is **no event engine, no subscription status stream, and no heartbeat timer** in this SDK. Do not port those designs from other PubNub SDKs, and do not document them.

## Key files

| File | Contents |
| --- | --- |
| `subscribe/subscribe.dart` | `mixin SubscribeDx on Core`: `subscribe(...)` (creates and starts), `subscription(...)` (creates, inactive until started), `unsubscribeAll()`, `getSubscribedChannelsForUUID`, `getSubscribedChannelGroupsForUUID`. Keeps one `Manager` per `Keyset`. |
| `subscribe/manager.dart` | `Manager` (`@nodoc`): owns the loop for one keyset. It merges the channels and groups of all live subscriptions, adding `-pnpres` channels when presence is requested, and exposes `whenStarts`, `restore`, `reconnect`, `unsubscribeAll`. |
| `subscribe/subscribe_loop/subscribe_loop.dart` | `SubscribeLoop`: an `async*` long-poll loop that yields `Envelope`s. |
| `subscribe/subscribe_loop/subscribe_loop_state.dart` | Immutable `SubscribeLoopState`, changed only through `clone(...)`. |
| `subscribe/subscribe_loop/subscribe_fiber.dart` | `SubscribeFiber`: a stand-in `Fiber` so the loop can ask the supervisor for diagnostics and strategies. |
| `subscribe/subscription.dart` | `Subscription`: lifecycle and typed streams. |
| `subscribe/envelope.dart` | `Envelope`: one decoded subscribe message. |
| `subscribe/events.dart` | `sealed class SubscriptionEvent` and its `final` subtypes: `MessageEvent`, `SignalEvent`, `MessageActionEvent`, `FileEvent`, `ObjectsEvent` (sealed, with `UuidMetadataEvent`, `ChannelMetadataEvent`, `MembershipMetadataEvent`), `DataSyncEvent`, `PresenceEvent`. |
| `subscribe/projection.dart` | DataSync projection channel naming ([datasync](datasync.md#real-time)). |
| `subscribe/extensions/keyset.dart` | `filterExpression` and `heartbeatInterval`, stored in keyset settings. |
| `subscribe/_endpoints/subscribe.dart` | `SubscribeParams` / `SubscribeResult`. |

## Loop behavior

- Every state change calls `update(...)` with a `clone`. Unless `skipCancel` is set, an update cancels the in-flight long-poll request by sending a `CancelException` through the loop's queue, and starts a new one with the new channel set. `CancelException` is control flow, not an error. (`UpdateException` is declared and caught but never thrown.)
- A successful response resets the retry count, stores the new timetoken and region, and yields envelopes.
- Decryption happens in the loop, not in `Subscription`. When a cipher key or `CryptoModule` is configured, the loop decrypts messages with `e` `null`, `0`, or `4` (messages and file events) on non-`-pnpres` channels. A decryption failure is attached to the envelope as `error`; it does not stop the loop.
- Errors go through `core.supervisor.runDiagnostics` and `runStrategies` with a `SubscribeFiber`. With no diagnostic or no strategy, the loop marks the state `isErrored` and yields the error to the stream. `Subscription.restore()` (or `subscribe()`, which reconnects) clears that state.
- On `signals.networkIsConnected` the loop cancels and re-issues its request with the same state. It does **not** clear `isErrored`, so an errored loop stays stopped until `restore()` or a reconnect. `SupervisorDx.reconnect()` emits `NetworkIsDownEvent`.
- Heartbeat: the interval is only sent as the `heartbeat` query parameter of the subscribe request (`subscribe/_endpoints/subscribe.dart`). An explicit heartbeat is `PresenceDx.announceHeartbeat` in `dx/presence/presence.dart`.
- Presence is not a separate call. `withPresence: true` adds the `-pnpres` channel names to the same loop, and envelopes on those channels parse as `PresenceEvent`.

## Request path

- Subscribe does **not** use `defaultFlow`. `SubscribeParams.toRequest()` (`subscribe/_endpoints/subscribe.dart`) adds `tt`, `tr`, `state`, `channel-group`, `auth`, `uuid`, `filter-expr`, `heartbeat`, and, with a `secretKey`, `timestamp` and the v2 signature itself. The loop then calls `handler.response` and `parser.decode` directly. Do not route subscribe through `defaultFlow` without removing those parameters from `SubscribeParams`, or they will be sent twice.
- Catch-up: `Manager._updateLoop` restarts the loop and passes the caller's timetoken as `customTimetoken`. After a response, the next timetoken is `customTimetoken` when set, otherwise the server's. `SubscribeLoopState.clone` clears `customTimetoken` when a new timetoken is passed. Read both before changing catch-up behavior.
- `FileEvent.url` is built by `buildFileUrl` (`dx/files/file_url.dart`) from the manager's origin. It adds its own `pnsdk`, `uuid`, and signature.

## Subscription lifecycle

- `subscribe()` resumes a paused subscription, or asks the manager to reconnect. `unsubscribe()` is an alias of `pause()`. `cancel()` (alias `dispose()`) closes the subscription's streams and removes it from the manager; a cancelled subscription cannot be reused.
- Lifecycle traps (`subscribe/manager.dart`, `subscribe/subscription.dart`):
  - `pause()` / `unsubscribe()` only detach the local listener. The channels stay in the server-side subscribe set (and in presence) until `cancel()`.
  - `subscription(...)` returns an object that is inactive locally, but its channels join the shared loop at once (`createSubscription` → `_updateLoop`).
  - Every add resets `tt` to `0`. That forces a new handshake for the whole keyset, and messages can be missed in the gap unless a `timetoken` is passed.
  - `removeSubscription` updates with `skipCancel: true`, so the in-flight long poll keeps the old channels for up to 300 s.
- `whenStarts` completes when the shared loop starts its next request with a non-zero `tt`. It never fires for the handshake (`tt=0`). When the loop is already running, it completes with the following request.
- Streams: `events` (all `SubscriptionEvent`s), `messages` (`Stream<Envelope>`), `presence`, `signals`, `messageActions`, `files`, `objects`, `dataSync`. They are broadcast streams backed by one controller, which `cancel()` closes.
- `pubnub.unsubscribeAll()` cancels every subscription of every manager; integration tests call it in teardown. `PubNub.dispose()` does **not** cancel subscriptions. It only releases logging and, for `NetworkingModule`, HTTP/2 connections.
- `withProjection` applies to `channels` only, never to channel groups. One subscription observes one projection; a second projection needs a second subscription.

## Invariants

- `SubscriptionEvent` and `ObjectsEvent` are `sealed`, and consumers `switch` over them exhaustively. Adding a subtype is a **breaking change**; it needs a `BREAKING CHANGES:` PR entry and a migration-guide item.
- Adding a subtype also means updating `SubscriptionEvent.fromEnvelope`, the `show` list in `pubnub/lib/pubnub.dart`, and every exhaustive `switch` on `events` in the package, examples, and tests.
- `SubscriptionEvent.fromEnvelope` is the only parser and must stay a pure mapping from an `Envelope`. Unknown message types, and payloads that throw while parsing, return `null` and are discarded rather than thrown. Unit tests exercise it directly with the wire fixtures in `pubnub/test/unit/subscribe/fixtures/`.
- A type-5 message that is not a DataSync payload is an ordinary `MessageEvent`. Never drop it ([datasync](datasync.md#real-time)).
- Keep one subscribe loop per keyset. Do not give each subscription its own HTTP loop.
- Keep `SubscribeLoopState` immutable. Add new state as a field plus a `clone` parameter, never as a mutable field on the loop.
- Timetokens stay `Timetoken` end to end (rule in [coding-standards](../coding-standards.md)).

## Testing

- Unit: `pubnub/test/unit/subscribe/`. Decode wire fixtures through `SubscriptionEvent.fromEnvelope` and assert the typed event. Loop and manager behavior go through `FakeNetworkingModule` with queued subscribe responses. For an example, see `pubnub/test/unit/subscribe/subscription_events_test.dart`: a `tt=0` handshake, then a `tt=<t>&tr=<r>` response with an `m` batch. Paths have no leading slash.
- Integration: `pubnub/test/integration/subscribe/`. Await `subscription.whenStarts` before triggering the event under test, and wait for events with `.timeout(...)`. Follow the `sdk-test` skill.
