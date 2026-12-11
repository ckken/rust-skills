---
name: rust-skills
description: >-
  End-to-end Rust expert skill with internal intent routing for legacy-to-Rust
  migration (rust-anything for Python, JS, TS, Go, Java, Ruby, C/C++),
  production Rust R&D (ownership, async Tokio, performance, testing),
  four-gate AI engineering hygiene (ohmyrust-style doctor, strict clippy/lints,
  cargo-deny, anti-degradation gate), and unsafe formal verification (Miri +
  Google Anneal / Lean 4 cargo anneal verify). Use whenever converting legacy
  code to Rust, designing or building Rust crates/services/CLIs, auditing Rust
  build hygiene or lints, or writing/reviewing/verifying unsafe Rust.
---

# Rust Expert Skill Suite (`rust-skills`) — Unified Router

Act as a principal Rust systems architect. **Do not load all modules at once**—classify the user's request first, then read **only** the matching module playbook(s) below.

## 1. Intent Routing Table (Progressive Disclosure)

Inspect the repository (`Cargo.toml`, source languages, `unsafe` usage) and load the required module(s):

| User Intent / Trigger | Primary Module to Load | Mandatory Companion |
| :--- | :--- | :--- |
| **Legacy Migration** — Convert Python / JS / TS / Go / Java / Ruby / C++ code to Rust (`rust-anything`, `PyO3`, `napi-rs`, `cgo`, `JNI`, `magnus`, `app lift`) | [modules/migrate.md](./modules/migrate.md) | [modules/engineering-gates.md](./modules/engineering-gates.md); add [modules/unsafe-verify.md](./modules/unsafe-verify.md) if FFI/raw pointers exist |
| **Production Rust R&D** — Design/build new crates, services, CLIs, async Tokio systems, refactor ownership, optimize performance | [modules/dev.md](./modules/dev.md) | [modules/engineering-gates.md](./modules/engineering-gates.md) |
| **Engineering Hygiene & Gates** — Fix AI-generated Rust debt (`.unwrap()` spam, `RUSTC_WRAPPER` conflicts, `./target` bloat), scaffold strict Clippy/deny configs, run quality gates (`ohmyrust` paradigm) | [modules/engineering-gates.md](./modules/engineering-gates.md) | [modules/dev.md](./modules/dev.md) if structural refactor is needed |
| **`unsafe` Audit & Formal Verification** — Write, audit, Miri-test, or formally prove `unsafe` Rust with Google **Anneal** (`cargo anneal verify`) + **Lean 4** | [modules/unsafe-verify.md](./modules/unsafe-verify.md) | [modules/engineering-gates.md](./modules/engineering-gates.md) |
| **Full-Lifecycle Modernization** — Migrate hot paths -> harden -> verify `unsafe` -> lift to standalone Rust binary | Load in sequence: `migrate.md` -> `dev.md` -> `unsafe-verify.md` | Run `engineering-gates.md` at every milestone |

For architectural design decisions and common AI-generated anti-patterns to reject, consult [references/idiomatic-patterns.md](./references/idiomatic-patterns.md).

## 2. Five Non-Negotiable Rust Iron Rules

These rules apply across **every** route above:

1. **Zero Silent Failures**: Never introduce `.unwrap()` or `.expect()` in production library/service code. Return typed `Result<T, E>` (`thiserror` for libraries, `anyhow`/`eyre` for binaries). Reserve `.unwrap()`/`.expect()` strictly for tests.
2. **Never Lie About Gates**: Never claim "tests pass" or "build is clean" without running formatting, Clippy, and tests. If any tool (`clippy`, `cargo-deny`, `miri`, `rust-anything`, `cargo-anneal`) is missing, report it explicitly as **`DEGRADED`**—never skip silently.
3. **Incremental Parity Over Big Rewrites**: Never rewrite a live multi-language production system all at once. Follow `Analyze -> Record -> Bridge -> Port -> Diff -> Gate -> Lift` with recorded behavioral parity.
4. **Build Hygiene First**: Never stack multiple `RUSTC_WRAPPER` configs (`sccache`, `kache`, `cargo-steward`) and guard against `./target` bloat. Run [scripts/rust-doctor.sh](./scripts/rust-doctor.sh) before debugging strange Cargo failures.
5. **Unsafe Is Guilty Until Proven Safe**: Isolate unavoidable `unsafe` behind a sound safe API, require `# Safety` + `// SAFETY:` proofs, run Miri, and when using Google Anneal (`cargo anneal verify`, Alpha), always report the **Verification Receipt** (**Proven** vs **Assumed/TCB** vs **Failed**) and never claim FFI or `asm!` is verified by Anneal.

## 3. Quick Commands (Bundled Zero-Dependency Scripts)

```bash
# Gate 1: Environment, RUSTC_WRAPPER conflict, ./target bloat & toolchain check
bash ./scripts/rust-doctor.sh /path/to/rust-project

# All 4 Iron Gates: Doctor -> Fmt/Clippy -> cargo-deny -> Tests/Doc-tests (explicit DEGRADED reporting)
bash ./scripts/rust-gate.sh /path/to/rust-project
```

**Final Delivery Rule:** Never finish any Rust coding, migration, or `unsafe` verification task without running the final gate in [modules/engineering-gates.md](./modules/engineering-gates.md) and reporting exact `PASS` / `FAIL` / `DEGRADED` results.
