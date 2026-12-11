# Incremental Migration & Rollback Checklist

Use this checklist before and after each ported unit in `modules/migrate.md`.

## Pre-Port Readiness Checklist

- [ ] **Unit Boundary Clear**: Inputs, outputs, side effects, and error contract are explicitly defined.
- [ ] **Hot Path Justified**: Chosen unit delivers measurable value (CPU/memory bottleneck, high defect rate, or leaf dependency needed for `app lift`).
- [ ] **Golden Corpus Recorded**: `rust-anything record` (or manual reversible-encoded golden fixture capture) covers:
  - [ ] Normal production-like inputs
  - [ ] Empty / null / zero / negative dividend **and** negative divisor / boundary inputs
  - [ ] Unicode / non-ASCII / malformed encoding inputs
  - [ ] `NaN`, `±Infinity`, `-0.0`, and large integers (reversibly encoded, not lossy plain JSON)
  - [ ] Error / exception paths
  - [ ] Deterministic clock (`--pin-clock` where supported) plus explicit `TZ` and `LC_ALL`
- [ ] **Rollback Toggle Ready**: A feature flag / env var (e.g., `USE_RUST_<UNIT>=1`) or bridge shim allows instant fallback to the legacy implementation and rollback has been smoke-tested.

## Per-Unit Verification Gate

- [ ] `rust-anything diff` (or manual harness) reports **0 divergences on the recorded corpus** (report corpus size and tolerances; do not overclaim unconstrained equivalence).
- [ ] Remaining obligations and host fallback rate are recorded explicitly.
- [ ] FFI boundary enforces full memory/ownership soundness (not just null/len checks), catches Rust panics (`catch_unwind`) and host exceptions cleanly, and documents `# Safety` contracts.
- [ ] Benchmark confirms throughput/latency improvement (or acceptable parity if porting a leaf unit toward `app lift`).
- [ ] Host language existing test suite passes with the Rust bridge enabled.
- [ ] `scripts/rust-gate.sh` (or `ohmyrust gate`) passes across all covered packages with every `DEGRADED` item disclosed.

## Pre-Lift Checklist (`app record -> app front-door -> app wire -> app replay -> app lift`)

- [ ] `rust-anything obligations --check` shows 0 remaining legacy obligations.
- [ ] `rust-anything app replay` and staging shadow traffic confirm HTTP/CLI status codes, headers, exit codes, and latency SLAs match or beat the legacy service.
- [ ] Operational parity confirmed: structured logging, metrics, graceful shutdown (`SIGTERM`), config/env parsing, and health checks.
