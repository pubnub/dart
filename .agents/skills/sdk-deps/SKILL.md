---
name: sdk-deps
description: Adds, upgrades and audits third-party Dart dependencies and their version constraints in pubnub/pubspec.yaml (dart pub add, upgrade, outdated, deps). Use when a dependency or its constraint must change or be reviewed. Not for the package's own version, which is release-managed (sdk-release).
---

# sdk-deps

1. **Approval.** New or widened production dependencies follow AGENTS.md "Ask first". Test-only dependencies are limited to `test` and `intl`. Do not add mocking or code-generation packages.
2. **How to change.** Edit the constraint in `pubnub/pubspec.yaml`, or use `dart pub add` / `dart pub upgrade <pkg>`, then run `dart pub get` in `pubnub/`. Never edit `pubspec.lock`.
3. **Only constraints reach consumers.** `pubspec.lock` is gitignored, and CI resolves fresh. Upgrading within a constraint changes nothing for consumers, and the constraint's lower bound is never exercised by default. Verify it:
   `(cd pubnub && dart pub downgrade)`, run the gates, then `(cd pubnub && dart pub upgrade)`.
4. **SDK floor.** A new dependency or version must support the floor in AGENTS.md "Conventions".
5. **Platform impact.** Dependencies reach the VM, dart2js, dart2wasm and Flutter. A dependency that imports `dart:io` is acceptable only behind the conditional-export pattern ([networking.md](../sdk-architecture/modules/networking.md)). Check dart2js with `.scripts/agent-test.sh web` (needs Chrome; ask first, it is live). The harness has no dart2wasm check; report it as not checked.
6. **Public-API impact.** A dependency type in a public signature is part of the API. Changing its major version is a breaking change for consumers.
7. **Validate:**
   - `.scripts/agent-check.sh --all`
   - `.scripts/agent-test.sh unit`
   - `dart pub publish --dry-run` from `pubnub/`. Compare its warnings with the known `form_data` warning in AGENTS.md "Known gaps".
8. **Report** the versions changed, the lower-bound check, the platform check, and any new warning, in the four fields (AGENTS.md "Boundaries"). Triaging `dart pub outdated` output is mechanical; a smaller-model subagent can summarize it.
