---
name: sdk-feature
description: Implements new or extended PubNub Dart SDK endpoints, parameters and public API, contract first, by copying the nearest peer. Use when asked to add, implement or support an API, endpoint, option or parameter. Not for behavior-preserving restructuring (sdk-refactor), bug fixes (sdk-debug) or dependency changes (sdk-deps).
---

# sdk-feature

Copy this checklist into your notes and tick it off:

```
- [ ] Contract recorded (source of every path, query, content type, status)
- [ ] Peer method found and read
- [ ] Endpoint implemented per feature-layer.md
- [ ] Public surface: export / show list / @nodoc / dartdoc + {@category}
- [ ] Tests written and passing
- [ ] Snippet added, or skipped with a reason
- [ ] Gates pass (AGENTS.md task loop step 4)
- [ ] Report written
```

1. **Contract first.** Take paths, query names, content types and status semantics from the task or a supplied spec. Never invent them. If neither exists, stop and ask for the operation's spec. Name the source in your final report.
2. **Find the peer.** Copy the nearest peer method and its `XParams` / `XResult`:
   - REST mixin: `pubnub/lib/src/dx/publish/publish.dart`, `pubnub/lib/src/dx/_endpoints/publish.dart`, `pubnub/test/unit/dx/publish_test.dart`, `pubnub/test/unit/dx/fixtures/publish.dart`.
   - Façade: `DataSyncDx.createUser` in `pubnub/lib/src/dx/datasync/datasync.dart`, tested in `pubnub/test/unit/dx/datasync/user_test.dart`.
3. **Implement** by following [feature-layer.md "Adding or changing an endpoint"](../sdk-architecture/modules/feature-layer.md). For DataSync, also read [datasync.md](../sdk-architecture/modules/datasync.md).
4. **Public surface.** Export new consumer types from the matching library with a `show` list. Keep `XParams` and other internals unexported, and mark public internals `/// @nodoc`. A new public method on a `PubNub` mixin is consumer API even without a `show` entry, because `src/default.dart` is exported whole. Document new public types with [sdk-docs](../sdk-docs/SKILL.md), including `{@category}`. Note widened visibility in the release entry body ([sdk-release](../sdk-release/SKILL.md)).
5. **Per-keyset state** goes in a keyset `settings` extension, not a new `Keyset` field. A new subscribe event subtype is a breaking change; see [subscribe.md](../sdk-architecture/modules/subscribe.md).
6. **Tests** through [sdk-test](../sdk-test/SKILL.md): validation boundaries, the encoded request (path, query, headers, body), response and error mapping, success and failure paths.
7. **Snippets.** Only `pubnub/example/datasync.dart` and `pubnub/example/access_manager.dart` have `// snippet.<name>` regions. Add a snippet there when the feature is in one of those areas, or when the task asks for one. Otherwise report it as skipped. Each region is self-contained and uses only released public API.
8. **Gate** with the AGENTS.md task loop step 4. Also run `dart pub publish --dry-run` from `pubnub/` when pubspec, exports or package layout changed.
9. **Report** the four fields (AGENTS.md "Boundaries"). Call out new network traffic, platform restrictions, and any web or WASM impact.
