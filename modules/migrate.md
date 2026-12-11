# Module: Zero-Downtime Legacy-to-Rust Migration (`rust-anything`)

Never perform a risky all-at-once "big rewrite" on a working multi-language codebase. Use the **`rust-anything`** separation-of-powers model: **you write the Rust implementation; the verification harness acts as the strict behavioral judge** that blocks shipping until parity matches on the recorded corpus.

## Supported Scope

- **Automatic `rust-anything` migration languages**: Python (`PyO3`), TypeScript / JavaScript (`napi-rs` / `wasm-bindgen`), Go (`cgo`), Ruby (`magnus`), Java (`JNI`), and C (`extern "C"`).
- **C++ interop**: Not listed as an automatic `rust-anything` source language; use manual `cxx` / `extern "C"` bridging with the same golden-corpus differential parity loop below.

---

## Playbook A — Incremental Unit Replacement

Use this loop for porting individual hot functions, parsers, codecs, or compute units with **zero downtime**:

```bash
# 1. Analyze repo & prioritize leaf units (compute hot paths, low side effects)
rust-anything analyze <repo_dir>

# 2. Scaffold Rust crate + host-language FFI bridge
rust-anything bridge <repo_dir> <unit_spec>
# For hot loops called repeatedly across FFI (where supported by host language):
rust-anything bridge <repo_dir> <unit_spec> --batch

# 3. Record golden behavior against the original runtime BEFORE porting
#    Note: --pin-clock applies only to supported bridge modes and pins wall-clock
#    time only (not locale or timezone — pin LC_ALL/TZ explicitly in the test env).
rust-anything record <crate_dir> [--pin-clock]

# 4. Implement unit semantics in <crate_dir>/src/port.rs (follow modules/dev.md;
#    audit any bridge/FFI unsafe via modules/unsafe-verify.md)

# 5. Replay recorded corpus against both legacy and Rust implementations
rust-anything diff <crate_dir>

# 6. Run migration parity gate + Rust four engineering gates
rust-anything gate <crate_dir>
bash "$SKILL_ROOT/scripts/rust-gate.sh" <crate_dir>
```

Before switching callers, verify [../references/migration-checklist.md](../references/migration-checklist.md) (rollback toggle, fallback rate, host test suite).

---

## Playbook B — Whole-App Lift (Pure Rust Binary)

Only after unit ports and app boundaries are ready for full service/CLI takeover, execute the complete app-lift sequence:

```bash
# 1. Record end-to-end CLI / HTTP behavior on the legacy app
rust-anything app record <repo_dir>

# 2. Generate the Rust front-door entrypoint (CLI args / HTTP router)
rust-anything app front-door <repo_dir>

# 3. Wire ported Rust units into the front-door
rust-anything app wire <repo_dir>

# 4. Replay recorded traffic/invocations against the wired app
rust-anything app replay <repo_dir>

# 5. Confirm zero remaining unported obligations & lift to standalone pure Rust
rust-anything obligations --check
rust-anything app lift <repo_dir>

# 6. Run full Rust engineering gates on the lifted workspace
bash "$SKILL_ROOT/scripts/rust-gate.sh" <lifted_crate_dir>
```

---

## Fallback When `rust-anything` Is Not Installed

1. Report explicitly: `rust-anything: DEGRADED (not installed — using manual golden-parity harness)`.
2. Preserve the exact same behavioral-parity discipline manually:
   - Record golden fixtures from the original runtime with pinned clock, `TZ=UTC`, `LC_ALL=C`, and **reversible typed encoding** for values that plain JSON corrupts (`NaN`, `±Infinity`, `-0.0`, arbitrary-precision BigInts, byte arrays, `undefined` vs `null`).
   - Scaffold the native bridge (`PyO3` / `napi-rs` / `cgo` / `JNI` / `magnus` / `cxx`).
   - Write a Rust differential test harness replaying all recorded fixtures and failing on any divergence.

## Mandatory Migration Receipt

Report honestly—never overclaim "100% equivalent everywhere":
- **Recorded Corpus Parity**: `0 divergences across N recorded cases` (state float tolerance & pinned env)
- **Remaining Obligations / Fallback Rate**: list any unported paths or host fallbacks still active
- **Canary & Rollback Toggle**: name the feature flag / env switch and confirm rollback was tested

## References

- [../references/bridge-matrix.md](../references/bridge-matrix.md)
- [../references/migration-checklist.md](../references/migration-checklist.md)
