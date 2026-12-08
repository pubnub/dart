---
name: sdk-refactor
description: Restructures PubNub Dart SDK code without a behavior change. Gates on the public-surface diff, checks the invariants, and adds characterization tests where coverage is missing. Use when asked to refactor, restructure, rename internals, split or move code. Not for fixes (sdk-debug) or new API (sdk-feature).
---

# sdk-refactor

```
- [ ] Public-surface diff is empty
- [ ] Invariants listed and checked
- [ ] Characterization tests added where coverage was missing; they pass before and after
- [ ] Gates pass (AGENTS.md task loop step 4), plus web if platform code changed
- [ ] Every observable difference reported
```

1. **The public surface must not change.** Compare the consumer libraries and the whole-exported `PubNub` class with the branch point. This also covers uncommitted work:
   `git diff $(git merge-base master HEAD) -- pubnub/lib/pubnub.dart pubnub/lib/crypto.dart pubnub/lib/logging.dart pubnub/lib/networking.dart pubnub/lib/src/default.dart`
   Any change to a `show` list, an `export`, or a public signature (including public members of `PubNub` mixins) is a public-API change: stop and report it, or revert it. If `dart_apitool` is already installed (`dart pub global list`), run it too. Never install it without asking.
2. Map callers and affected modules with [sdk-architecture](../sdk-architecture/SKILL.md). Keep platform boundaries intact.
3. Write down the invariants that apply, then check each one:
   - overloads, types, nullability and defaults
   - `Ensure` validation, error category and message text
   - event order and timing on subscriptions
   - retry: the networking `RetryPolicy` applies to subscribe only (`pubnub/lib/src/networking/meta/strategy.dart`); `sendFile` has its own file-message publish retry loop (`pubnub/lib/src/dx/files/files.dart`); cancellation behavior
   - network traffic: there is no heartbeat timer; heartbeat is only the subscribe `heartbeat` parameter or an explicit `announceHeartbeat` call
   - stream and controller cleanup, and `Timetoken` handling
4. Rely on existing tests. Add characterization tests ([unit-tests.md](../sdk-test/references/unit-tests.md)) only for invariants nothing covers, and run them before and after the change.
5. Do not mix behavior fixes into a refactor. List any you find as follow-ups.
6. Gate with the AGENTS.md task loop step 4. If platform-conditional code changed, also run `.scripts/agent-test.sh web` (needs Chrome; ask first, it is live).
7. Report every observable difference, however small. "Refactor" alone is not a compatibility claim.
