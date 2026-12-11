# Module: Four Engineering Iron Gates (`ohmyrust` Paradigm)

Prevent AI coding sessions from producing broken or bloated Rust repos (stacked `RUSTC_WRAPPER` conflicts, multi-GB `./target` bloat, `.unwrap()` spam, skipped lints/fmt, and false "tests pass" claims).

Run the deterministic **`Doctor -> Init -> Build -> Gate`** loop using `ohmyrust` (`doctor.mjs` / `init.mjs` / `gate.mjs`) if installed in the target repo, or this skill's bundled scripts ([../scripts/rust-doctor.sh](../scripts/rust-doctor.sh) and [../scripts/rust-gate.sh](../scripts/rust-gate.sh)).

## The Four Iron Gates

| Gate | Purpose | Enforcement |
| :--- | :--- | :--- |
| **Gate 1: Environment & Build Hygiene** | Catch build conflicts & disk bloat before compiling | Detect duplicate `RUSTC_WRAPPER` / `RUSTC_WORKSPACE_WRAPPER` across env & `.cargo/config.toml` (exit `2`); warn on `./target > 5GB`; audit toolchain availability |
| **Gate 2: Static & Lint Ironclad** | Ban lazy AI patterns at compile time | `cargo fmt --all -- --check`; strict `clippy.toml` (`max-fn-params-bools = 0`) + `[lints]` denying `unwrap_used`, `expect_used`, `await_holding_lock`, `dbg_macro`, `undocumented_unsafe_blocks`; `cargo clippy --all-targets --all-features -- -D warnings` |
| **Gate 3: Dependency & Supply-Chain Audit** | Prevent CVEs, wildcard deps & license issues | `deny.toml` + `cargo deny check`; mark explicitly as `DEGRADED` if `cargo-deny` or `deny.toml` is missing |
| **Gate 4: Verification & Anti-Degradation** | Prove tests actually pass — zero silent skips | `cargo nextest run` (or `cargo test --all-targets`) + `cargo test --doc`; report every missing check explicitly as `DEGRADED` |

## Execution Loop

### Step 1: Audit (`Doctor`)
```bash
# If ohmyrust is in the repo:
node skills/ohmyrust/scripts/doctor.mjs   # or: npm run doctor

# Otherwise, run the bundled script:
bash ../scripts/rust-doctor.sh /path/to/rust-project
```
- Exit `2` means stacked `RUSTC_WRAPPER` conflict (`sccache` + `kache` + `cargo-steward`, etc.) — resolve before running Cargo.

### Step 2: Scaffold Guardrails (`Init`)
When initializing a crate or hardening an existing repo:
1. If `ohmyrust` is installed: `node skills/ohmyrust/scripts/init.mjs`.
2. Otherwise copy/merge this skill's templates:
   - [../resources/clippy.toml](../resources/clippy.toml) -> workspace root `clippy.toml`
   - [../resources/Cargo.lints.toml](../resources/Cargo.lints.toml) -> merge into `Cargo.toml` (`[lints]` or `[workspace.lints]`)
   - [../resources/deny.toml](../resources/deny.toml) -> workspace root `deny.toml`

### Step 3: Build & Fix Root Causes (`Build`)
- Run `cargo check --all-targets`, then fix Clippy warnings at the root cause.
- Never suppress real safety/error lints with bare `#[allow(...)]`; if truly unavoidable, use `#[expect(clippy::..., reason = "...")]`.

### Step 4: Final Gate (`Gate`)
```bash
# If ohmyrust is in the repo:
node skills/ohmyrust/scripts/gate.mjs     # or: npm run gate

# Otherwise, run the bundled 4-gate script:
bash ../scripts/rust-gate.sh /path/to/rust-project
```

### Mandatory Reporting Contract
Always report all 4 gates explicitly in the final reply:
- `PASS` — executed and exited `0`
- `FAIL` — failed (fix before claiming done)
- `DEGRADED` — tool or config absent; state clearly what could not run and how to install it
