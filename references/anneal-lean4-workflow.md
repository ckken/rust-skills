# Google Anneal + Lean 4 Verification Workflow

Detailed reference for `modules/unsafe-verify.md` when using `google/anneal`.

## 1. Mandatory Precheck (Alpha Constraints)

Before invoking Anneal, inspect the environment and target manifest:
1. Check `cargo anneal --version` (or installed Anneal CLI), host OS/arch, and supported profiles.
2. **Manifest Compatibility Check (`docs/alpha.md`)**:
   - Anneal's Cargo manifest shortcut explicitly rejects `[lints]`, `[workspace.lints]`, and common `.cargo/config.toml` `[build]` sections.
   - If your production workspace enables `[lints]` / `[workspace.lints]` (per `modules/engineering-gates.md`):
     - Do **not** blindly run bare `cargo anneal verify` on that manifest and expect it to work.
     - Either follow Anneal's upstream initialization & explicit proof/request workflow where supported, **or** extract the verification kernel into a clean standalone **verification fixture crate** without rejected manifest keys, pin the exact source commit + SHA-256 digest of the extracted code, and state in the receipt that verification covers **only that fixture and named functions**.
   - If host, manifest, or target Rust features are unsupported, report `Anneal: DEGRADED/UNSUPPORTED` clearly rather than fabricating verification results.

## 2. How Anneal Works Under the Hood

1. **MIR & Build Capture**: Captures Rust **MIR** (Mid-level Intermediate Representation), target memory layout, and compiler flags.
2. **Mechanized Semantics**: Translates obligations against Anneal's mechanized model of Rust MIR semantics in **Lean 4** (cross-checked against references such as `lean-miri` and `MiniRust`).
3. **Sandboxed Tactics + Small Trusted Kernel**: Untrusted Lean proof-search tactics run in sandboxes; Lean 4's small, trusted core kernel independently verifies the final proof terms.
4. **Receipt & TCB Audit Output**: Emits a human-readable **Verification Receipt** (and machine-readable JSON receipt where supported) plus a **Trusted Computing Base (TCB)** audit log.

## 3. The Three Verification Artifacts

| Artifact | Role | Authoring Guidelines |
| :--- | :--- | :--- |
| **1. Rust Target Code** | Self-contained crate / fixture `src/` | Keep verification targets modular and pure where possible; isolate FFI / I/O outside verified kernels |
| **2. Formal Specification** | External Lean 4 module (`.lean`) | State exact preconditions (bounds, non-overflow, alignment) and postconditions (return contract & UB-freedom) |
| **3. Lean 4 Proof** | External Lean 4 module (`.lean`) | Discharge obligations cleanly without `sorry`; avoid extra `axiom` declarations that bloat the TCB |

## 4. Complete Receipt Template (Six-State Classification)

Always archive the JSON receipt (if produced) and report all metadata & states honestly:

```markdown
### Anneal Verification Receipt (Alpha)
- **Anneal Version / Profile / Host**: `<version> | <profile> | <target_triple>`
- **Scope & Source Binding**: `<crate or fixture>::<fn_list> @ <git_sha> (sha256: <digest>)`
- **Proven**: `<functions/theorems checked by Lean 4 kernel>`
- **Assumed / TCB / Taint**: `<external axioms, layout/rustc assumptions, taint entries>`
- **Counterexample / Confirmed Bug**: `<reproducible UB path or violated postcondition, if any>`
- **Unproven / Incomplete Proof**: `<timeouts, sorry, or unfinished proof obligations>`
- **Out-of-Scope**: `<FFI, asm!, or unmodeled pointer ops — state Miri/fuzzing fallback>`
- **Blocked (Tool / Env)**: `<unsupported manifest/host or missing toolchain, if any>`
```

## 5. Red Flags in a Verification Receipt

Escalate immediately if you see:
- `sorry` or unintended `axiom` entries sneaking into the Lean 4 proof.
- Vacuous specifications (`False -> anything`) where contradictory preconditions make proofs pass trivially.
- A verified fixture crate whose source has drifted from the production crate commit/SHA-256 digest.
- Unvalidated raw FFI inputs entering a verified helper across an unverified boundary.

## 6. Complementary Verification Matrix (Covering Anneal's Alpha Gaps)

| Code Category | Primary Verifier | Secondary Verifier |
| :--- | :--- | :--- |
| Scalar arithmetic, bit-packing, state transitions, safe-by-contract kernels | **Google Anneal** (compatible crate or digest-bound fixture) | `proptest` / `kani` |
| Experimental raw-pointer / slice indexing invariants | **Anneal (experimental profile)** + **Miri** (`> 0` executed tests) | `cargo-fuzz` + manual `// SAFETY:` proof |
| `extern "C"` FFI shims (`PyO3`, `napi-rs`, `cgo`, `JNI`, `magnus`, `cxx`) | Manual soundness proof + `catch_unwind` + host exception guard + `cargo-fuzz` | Sanitizers (`ASan` / `UBSan` on foreign side) |
| Inline assembly (`core::arch::asm!`) / SIMD intrinsics | Manual ISA/ABI review + differential tests against scalar reference | Hardware test matrix |
