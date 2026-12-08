---
name: sdk-debug
description: Investigates PubNub Dart SDK bugs, regressions and customer-reported issues. Gathers evidence, classifies the root cause, writes a failing test first, then makes the narrow fix. Use when SDK behavior is wrong, regressed or intermittent in an app. Not for a test that is flaky or broken on its own (sdk-test), or for new behavior (sdk-feature).
---

# sdk-debug

```
- [ ] Evidence collected
- [ ] Cause classified
- [ ] Path traced
- [ ] Failing test written; FAIL output recorded
- [ ] Narrow fix; test passes
- [ ] Gates pass (AGENTS.md task loop step 4)
- [ ] Report written
```

1. **Evidence first.** Collect the SDK version, the Dart and Flutter versions, the platform (VM, web dart2js or dart2wasm, Flutter target), the configuration with secrets removed, and expected versus actual behavior. Ask only for inputs that block diagnosis. Refer to keys by name; never print their values.
   - Logs: ask for, or capture, SDK logs with `StreamLogger.root('root', logLevel: Level.all)` and `provideLogger(logger, () async { ... })` from `package:pubnub/logging.dart`. See `pubnub/example/logging.dart`. Redact keys before sharing.
   - Regression: `git diff v<last-good>..HEAD -- pubnub/lib/src/<area>`. Tags are `vX.Y.Z`.
2. **Classify the cause** as one of: service or configuration, contract mismatch, timing or resource leak, or SDK defect. Do not present an unexecuted reproduction as confirmed.
3. **Trace** with [sdk-architecture](../sdk-architecture/SKILL.md):
   - REST call: feature method → `Ensure` / keyset → `XParams.toRequest()` → `defaultFlow` → networking → parser → `XResult.fromJson`, or the error mapper.
   - Subscription: `Manager` → `SubscribeLoop` → `SubscriptionEvent.fromEnvelope` → `Subscription` stream.
   - Encryption: publish, or decrypt in the loop → `CryptoModule` → cryptor chosen by header identifier.
4. **Failing test first** ([sdk-test](../sdk-test/SKILL.md)).
   - REST: use the "Fake networking" section of [unit-tests.md](../sdk-test/references/unit-tests.md).
   - Subscribe loop: copy `pubnub/test/unit/subscribe/subscription_events_test.dart` (around line 392). It queues a `tt=0` handshake response, then a `tt=<t>&tr=<r>` response carrying an `m` batch, then listens. Subscribe mock paths there have no leading slash, for example `'v2/subscribe/demo/ch/0?tt=0&uuid=test'`.
   - Run `.scripts/agent-test.sh <file> --name '<regex>'` and record that it fails for the reported reason.
5. **Narrow fix.** Change only the code on the failing path. Rerun the failing test, then gate with the AGENTS.md task loop step 4. Record the results before and after.
6. **BLOCKED.** If a gate or test returns BLOCKED (missing keys, no Chrome, packages not fetched), report the hypothesis as unverified and name the exact command that would confirm it.
7. **Report.** A fix can change behavior that customers depend on, such as an exception type, a retry or a timetoken. Report the root cause, the behavior change, and who it affects, in the four fields (AGENTS.md "Boundaries").
