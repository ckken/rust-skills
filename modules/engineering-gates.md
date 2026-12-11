# Module: Four Engineering Iron Gates (`ohmyrust` Paradigm)

Prevent AI coding sessions from producing broken or bloated Rust repos (stacked Cargo wrapper layers, multi-GB target cache bloat, `.unwrap()` spam, uninherited workspace lints, skipped non-default members, and false "tests pass" claims).

Run the deterministic **`Doctor -> Init -> Build -> Gate`** loop. Resolve `$SKILL_ROOT` as the absolute directory containing `SKILL.md`, and pass the target Rust repository path as `$PROJECT_DIR`.

## The Four Iron Gates

| Gate | Purpose | Enforcement |
| :--- | :--- | :--- |
| **Gate 1: Environment & Build Hygiene** | Catch Cargo wrapper conflicts & cache bloat before compiling | Compute effective `rustc-wrapper` vs `rustc-workspace-wrapper` layers across env (`RUSTC_WRAPPER`, `CARGO_BUILD_RUSTC_WRAPPER`, `RUSTC_WORKSPACE_WRAPPER`, `CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER`) and ancestor `.cargo/config(.toml)`. If stacked -> **exit `2` and short-circuit all Cargo gates**. Measure real `target_directory` (honoring `CARGO_TARGET_DIR` & symlinks). |
| **Gate 2: Static, Clippy & Effective Lint Policy** | Ban lazy AI patterns and prove lints are actually active | `2a`: `cargo fmt --all -- --check`; `2b`: `cargo clippy` across all covered packages with `-D warnings`; `2c`: verify every covered member actually enforces/inherits required strict lints (`unwrap_used`, `expect_used`, `await_holding_lock`, `undocumented_unsafe_blocks`, plus `fn_params_excessive_bools` when `max-fn-params-bools = 0` is set). Missing/uninherited rules -> **`DEGRADED`**. |
| **Gate 3: Dependency & Supply-Chain Audit** | Prevent CVEs, wildcard deps & license issues | `cargo deny` using explicit `--deny-config` (or project/workspace `deny.toml`) with the same feature flags; missing tool/config -> **`DEGRADED`**. |
| **Gate 4: Verification & Anti-Degradation** | Prove tests actually ran across all covered packages | `4a`: `cargo nextest run` (or `cargo test --all-targets`) across the exact same scope (`--workspace` by default in workspaces), reporting executed test count (`0` tests -> **`DEGRADED`**); `4b`: `cargo test --doc` when library targets exist, or **`N/A`** on pure binary crates. |

---

## Execution Loop

### Step 1: Audit (`Doctor`)

Prefer the official **`ohmyrust`** CLI when installed (`command -v ohmyrust`), otherwise run the bundled zero-dependency script:

```bash
# Preferred when `ohmyrust` CLI is installed:
ohmyrust doctor --cwd "$PROJECT_DIR"

# Bundled fallback (works from any CWD):
bash "$SKILL_ROOT/scripts/rust-doctor.sh" "$PROJECT_DIR"
```

- **Exit `2` (Stacked Wrapper Conflict)**: Stop immediately and consolidate wrappers before running any Cargo build. (Same wrapper in env + config is a harmless Cargo override, not a conflict.)
- **Upstream Coverage Note**: `ohmyrust gate` may also run `cargo-audit`, `cargo-machete`, project overrides, or optional proof receipts; report clearly which runner (`ohmyrust` vs bundled `rust-gate.sh`) and exact check list executed.

### Step 2: Scaffold Guardrails (`Init`)

> **Anneal Alpha Compatibility Warning**: Google Anneal's Cargo manifest shortcut currently rejects `[lints]` / `[workspace.lints]` and common `.cargo/config.toml` `[build]` sections. If a crate is targeted by Anneal's manifest shortcut, read [./unsafe-verify.md](./unsafe-verify.md) before modifying its `Cargo.toml`.

1. If `ohmyrust` CLI is installed, **preview first** before applying:
   ```bash
   ohmyrust init --cwd "$PROJECT_DIR" --dry-run
   # Apply only when scaffolding is within task scope:
   ohmyrust init --cwd "$PROJECT_DIR" --apply
   ```
2. Otherwise apply this skill's templates from `$SKILL_ROOT/resources/`:
   - [../resources/clippy.toml](../resources/clippy.toml) -> workspace root `clippy.toml`
   - [../resources/Cargo.lints.toml](../resources/Cargo.lints.toml) -> apply Option A (single crate) or Option B (`[workspace.lints.*]` + `[lints] workspace = true` in **every** member crate!)
   - [../resources/deny.toml](../resources/deny.toml) -> workspace root `deny.toml`

### Step 3: Build & Fix Root Causes (`Build`)
- Run `cargo check --workspace --all-targets` (or project-defined feature matrix), then fix warnings at the root cause.
- Never silence real safety/error lints with bare `#[allow(...)]`; when an exception is genuinely justified, use `#[expect(clippy::..., reason = "...")]`.

### Step 4: Execute the Full Quality Gate (`Gate`)

```bash
# Preferred when `ohmyrust` CLI is installed:
ohmyrust gate --cwd "$PROJECT_DIR"

# Bundled fallback (supports workspaces, mutually exclusive features, targets & strict mode):
bash "$SKILL_ROOT/scripts/rust-gate.sh" "$PROJECT_DIR"

# Examples for custom feature matrices / single package / strict CI:
bash "$SKILL_ROOT/scripts/rust-gate.sh" --strict "$PROJECT_DIR"
bash "$SKILL_ROOT/scripts/rust-gate.sh" --no-default-features --features "tokio-rt" "$PROJECT_DIR"
bash "$SKILL_ROOT/scripts/rust-gate.sh" --package my-core --deny-config ./deny.toml "$PROJECT_DIR"
```

## Mandatory Reporting Contract

Always include the runner used, covered packages, feature/target flags, and exact status of every gate:
- `PASS` — executed and passed (include executed test counts for Gate 4)
- `FAIL` — failed (fix before claiming done; exit `2` if blocked by Gate 1)
- `DEGRADED` — tool missing, lint policy missing/uninherited, or 0 tests executed (state clearly what did not run)
- `N/A` — genuinely inapplicable (e.g., Gate 4b doc-tests on a pure binary crate)
