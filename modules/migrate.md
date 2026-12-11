# Module: Zero-Downtime Legacy-to-Rust Migration (`rust-anything`)

Never perform a risky all-at-once "big rewrite" on a working multi-language codebase. Use the **`rust-anything`** separation-of-powers model: **you write the Rust implementation; the verification harness acts as the strict behavioral judge** that blocks shipping until parity matches 100%.

## 7-Step Incremental Loop

```text
Analyze -> Record -> Bridge -> Port -> Diff -> Gate -> Lift
```

### Step 1: Analyze & Prioritize (`analyze`)
1. Run `rust-anything analyze` (or invoke the `analyze` MCP tool if `rust-anything mcp` is connected) on the legacy repository.
2. Inspect the dependency graph, compute hot paths, and unit readiness scores.
3. Pick **leaf units first** (pure functions, parsers, codecs, pricing/scoring engines, crypto/hashing, tight loops) with clean input/output contracts.
4. Review [../references/migration-checklist.md](../references/migration-checklist.md) for risk boundaries and rollback toggles before editing.

### Step 2: Record Golden Behavior (`record` / `app_shadow`)
1. Before writing Rust, capture real-world inputs, edge cases, fuzz inputs, and semantic traps against the original runtime using `rust-anything record` (or `app_shadow` for CLI/HTTP services).
2. Capture **all observable behavior**:
   - Return values & IEEE-754 floating-point quirks (`NaN`, `-0.0`, tolerance bounds)
   - Thrown exceptions / error types / messages
   - `stdout` / `stderr` side effects
   - Non-determinism pinned via `--pin-clock` (timestamps, RNG seeds, locale/timezone)
3. **Rule**: Never port a unit without a recorded behavioral oracle.

### Step 3: Scaffold Native Bridge (`bridge`)
1. Generate the Rust crate and host-language FFI bridge via `rust-anything bridge` so callers keep invoking the exact same API with **zero downtime**.
2. Pick the idiomatic bridge from [../references/bridge-matrix.md](../references/bridge-matrix.md):
   - **Python** -> `PyO3` (`maturin`)
   - **TypeScript / JavaScript** -> `napi-rs` (Node) or `wasm-bindgen` (Web/Edge)
   - **Go** -> `cgo` (`extern "C"`)
   - **Java** -> `JNI` (`jni` crate)
   - **Ruby** -> `magnus`
   - **C / C++** -> `extern "C"` (`cbindgen` / `cxx`)
3. For tight loops called millions of times across FFI, use **batch crossing** (`codegen_batch` / slice APIs) so data crosses into Rust once and runs natively across cores (e.g., `rayon`).

### Step 4: Port Unit Idiomatically (`src/port.rs`)
1. Implement the unit in the scaffolded crate (`src/port.rs` and domain submodules).
2. Translate **semantics, not line-by-line syntax**:
   - Preserve exact legacy edge cases (Python floored division/modulo on negatives, JS/Java UTF-16 vs Rust UTF-8 string indexing, Go `nil` vs empty slices).
   - Write panic-free, safe Rust following [./dev.md](./dev.md).
   - Isolate FFI/pointer `unsafe` inside the bridge adapter and audit via [./unsafe-verify.md](./unsafe-verify.md).

### Step 5: Differential Verification (`diff`)
1. Replay every recorded case against both original and Rust implementations via `rust-anything diff`.
2. Never silently "fix" legacy quirks unless explicitly approved; re-run until **100% behavioral parity** passes.

### Step 6: Engineering & Parity Gate (`gate`)
1. Run `rust-anything gate` to verify parity and obligations.
2. Run [./engineering-gates.md](./engineering-gates.md) (`../scripts/rust-gate.sh`) on the Rust crate.
3. Confirm the host application's existing test suite passes with the Rust bridge active.

### Step 7: Whole-App Lift (`obligations --check` -> `app lift`)
Once all targeted units pass without legacy fallbacks:
1. Run `rust-anything obligations --check` to confirm 0 remaining unported obligations.
2. Run `rust-anything app lift` to switch the bridged CLI or HTTP service into a standalone pure-Rust binary.
3. Re-run shadow/integration tests and the four engineering gates.

## Fallback When `rust-anything` Is Absent

1. Report explicitly: `rust-anything: DEGRADED (not installed — using manual golden-parity harness)`.
2. Preserve the same 7-step discipline: dump JSON golden fixtures from the original runtime (including errors & pinned clocks), scaffold the native bridge (`PyO3`/`napi-rs`/`cgo`/`JNI`/`magnus`), and replay all golden fixtures in Rust differential tests.

## References

- [../references/bridge-matrix.md](../references/bridge-matrix.md)
- [../references/migration-checklist.md](../references/migration-checklist.md)
