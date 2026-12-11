# Incremental Migration & Rollback Checklist

Use this checklist before and after each ported unit in `rust-migrate`.

## Pre-Port Readiness Checklist

- [ ] **Unit Boundary Clear**: Inputs, outputs, side effects, and error contract are well-defined.
- [ ] **Hot Path Justified**: Chosen unit delivers real value (CPU/memory bottleneck, high bug rate, or leaf dependency needed for lifting).
- [ ] **Golden Corpus Recorded**: `rust-anything record` (or golden fixture capture) covers:
  - [ ] Normal production-like inputs
  - [ ] Empty / null / zero / negative / boundary inputs
  - [ ] Unicode / non-ASCII / malformed encoding inputs
  - [ ] Error / exception paths
  - [ ] Deterministic clock & RNG (`--pin-clock`)
- [ ] **Rollback Toggle Ready**: A feature flag / env var (e.g., `USE_RUST_<UNIT>=1`) or clean bridge shim allows instant fallback to the legacy implementation without redeployment.

## Per-Unit Verification Gate

- [ ] `rust-anything diff` reports **0 behavioral divergences** against the recorded corpus.
- [ ] FFI boundary catches all panics and validates UTF-8 / pointer lengths / nullability safely.
- [ ] Benchmark confirms throughput/latency improvement (or parity if porting a leaf unit for eventual `app lift`).
- [ ] Host language existing test suite passes 100% with the Rust bridge enabled.
- [ ] `rust-engineering-gates` (`rust-gate.sh`) passes with no hidden DEGRADED failures ignored.

## Pre-Lift Checklist (`rust-anything app lift`)

- [ ] `rust-anything obligations --check` shows 0 remaining legacy obligations.
- [ ] Shadow traffic or staging replay confirms HTTP/CLI status codes, headers, exit codes, and latency SLAs match or beat the legacy service.
- [ ] Operational parity confirmed: structured logging, metrics, graceful shutdown (`SIGTERM`), config/env parsing, and health checks.
