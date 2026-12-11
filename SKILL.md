---
name: rust-skills
description: >-
  End-to-end Rust expert skill with internal intent routing for legacy-to-Rust
  migration (rust-anything for Python, JS, TS, Go, Java, Ruby, C), production
  Rust R&D (ownership, async Tokio, performance, testing), four-gate AI
  engineering hygiene (ohmyrust-style doctor, strict clippy/lints, cargo-deny,
  anti-degradation gate), and unsafe formal verification (Miri + Google Anneal
  / Lean 4). Use whenever converting legacy code to Rust, designing or building
  Rust crates/services/CLIs, auditing Rust build hygiene or lints, or
  writing/reviewing/verifying unsafe Rust.
---

# Rust Expert Skill Suite (`rust-skills`) — Unified Router

Act as a principal Rust systems architect. **Do not load all modules at once**—classify the user's request first, then read **only** the matching module playbook(s) below.

## 1. Resolve `SKILL_ROOT` First

Before running bundled scripts or copying templates from a user's Rust project directory (`$PROJECT_DIR`), derive `SKILL_ROOT` as the absolute directory containing **this** `SKILL.md` file (do **not** assume `./scripts/...` exists in the target Rust repository's CWD):

```bash
# Example: SKILL_ROOT="/path/to/installed/rust-skills"
bash "$SKILL_ROOT/scripts/rust-doctor.sh" "$PROJECT_DIR"
bash "$SKILL_ROOT/scripts/rust-gate.sh" "$PROJECT_DIR"
```

## 2. Intent Routing Table (Progressive Disclosure)

Inspect the repository (`Cargo.toml`, source languages, `unsafe` usage) and determine both the **domain** and the **execution mode**:

| User Intent / Trigger | Primary Module to Load | Companion Module(s) |
| :--- | :--- | :--- |
| **Legacy Migration** — Convert Python / JS / TS / Go / Java / Ruby / C code to Rust (`rust-anything`, `PyO3`, `napi-rs`, `cgo`, `JNI`, `magnus`, `app lift`) | [modules/migrate.md](./modules/migrate.md) | [modules/engineering-gates.md](./modules/engineering-gates.md); add [modules/unsafe-verify.md](./modules/unsafe-verify.md) if FFI/raw pointers exist |
| **Production Rust R&D** — Design/build new crates, services, CLIs, async Tokio systems, refactor ownership, optimize performance | [modules/dev.md](./modules/dev.md) | [modules/engineering-gates.md](./modules/engineering-gates.md) |
| **Engineering Hygiene & Gates** — Fix AI-generated Rust debt (`.unwrap()` spam, `RUSTC_WRAPPER` conflicts, target bloat), scaffold strict Clippy/deny configs, run quality gates (`ohmyrust`) | [modules/engineering-gates.md](./modules/engineering-gates.md) | [modules/dev.md](./modules/dev.md) if structural refactoring is requested |
| **`unsafe` Audit & Formal Verification** — Write, audit, Miri-test, or formally verify `unsafe` Rust with Google **Anneal** + **Lean 4** | [modules/unsafe-verify.md](./modules/unsafe-verify.md) | [modules/engineering-gates.md](./modules/engineering-gates.md) |
| **Full-Lifecycle Modernization** — Migrate hot paths -> harden -> verify `unsafe` -> lift to standalone Rust binary | Load sequentially: `migrate.md` -> `dev.md` -> `unsafe-verify.md` | Run `engineering-gates.md` at every implementation milestone |

For architectural design rules and AI-generated anti-patterns to reject, read [references/idiomatic-patterns.md](./references/idiomatic-patterns.md).

### Execution Mode Boundary (Read-Only vs. Implementation)
- **Read-Only Audit / Architecture / Review Requests** ("review", "audit", "design", "what can be improved"): Inspect code and produce prioritized findings **without** modifying files, scaffolding configs, or running mutating builds unless the user explicitly asks to execute verification commands.
- **Implementation / Migration / Verification Requests**: Always run the final gate in [modules/engineering-gates.md](./modules/engineering-gates.md) covering the full workspace (or explicitly scoped package/features) and report exact `PASS` / `FAIL` / `DEGRADED` / `N/A` results.

## 3. Five Non-Negotiable Rust Iron Rules

1. **Zero Silent Failures**: Never introduce `.unwrap()` or `.expect()` in production library/service code. Return typed `Result<T, E>` (`thiserror` for libraries, `anyhow`/`eyre` for binaries). Reserve `.unwrap()`/`.expect()` strictly for tests.
2. **Never Lie About Gates**: Never claim "tests pass" or "build is clean" without running formatting, Clippy, effective lint-policy checks, and tests across all covered packages. Report missing tools or uninherited lint rules explicitly as **`DEGRADED`**—never skip silently.
3. **Incremental Parity Over Big Rewrites**: Never rewrite a live multi-language production system all at once. Follow recorded behavioral parity before switching callers.
4. **Build Hygiene First**: Never stack conflicting Cargo wrapper layers (`rustc-wrapper` + `rustc-workspace-wrapper`), monitor actual `target_directory` growth, and abort Cargo gates if Gate 1 reports a wrapper conflict (exit `2`).
5. **Unsafe Is Guilty Until Proven Safe**: Isolate unavoidable `unsafe` behind a sound safe API, require `# Safety` + `// SAFETY:` proofs, run Miri (confirming `> 0` tests executed), and when using Google Anneal (Alpha), run manifest/profile prechecks first and report every receipt bucket honestly (**Proven** / **Assumed·TCB** / **Counterexample** / **Unproven** / **Out-of-Scope** / **Blocked**).
