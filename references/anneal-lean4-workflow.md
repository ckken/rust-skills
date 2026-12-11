# Google Anneal + Lean 4 Verification Workflow

Detailed reference for `rust-unsafe-verify` when using `google/anneal` (`cargo anneal verify`).

## 1. How Anneal Works Under the Hood

When you run `cargo anneal verify`:
1. **MIR & Build Capture**: Anneal intercepts `cargo` to capture exact Rust **MIR** (Mid-level Intermediate Representation), target memory layout, and compiler flags.
2. **Mechanized Semantics**: Verification obligations are generated against Anneal's mechanized model of Rust MIR semantics in **Lean 4** (cross-checked against references such as `lean-miri` and `MiniRust`).
3. **Sandboxed Proof Search + Small Trusted Kernel**: Untrusted Lean tactics execute inside sandboxes to search/build proofs, while Lean 4's small, trusted core kernel independently verifies the final proof terms.
4. **Receipt & TCB Audit Output**: Anneal emits a human-readable **Verification Receipt** plus an audit log of the **Trusted Computing Base (TCB)**.

## 2. The Three Required Artifacts

| Artifact | Location / Role | Authoring Guidelines |
| :--- | :--- | :--- |
| **1. Rust Target Code** | Crate `src/` (`Cargo.toml`) | Keep verification targets modular and pure where possible; isolate FFI / I/O outside the verified core |
| **2. Formal Specification** | External Lean 4 module (`.lean`) | State exact preconditions (e.g., index bounds, non-overflow, alignment) and postconditions (exact return relationship & UB-freedom) |
| **3. Lean 4 Proof** | External Lean 4 module (`.lean`) | Discharge every obligation cleanly without `sorry`; minimize custom `axiom` declarations so they don't bloat the TCB |

## 3. Reading the Verification Receipt Correctly

Every report handed back to the user after `cargo anneal verify` MUST include:

```markdown
### Anneal Verification Summary (Alpha)
- **Target Crate / Functions**: `<crate>::<fn_list>`
- **Proven**: `<functions/theorems checked by Lean 4 kernel>`
- **Assumed / TCB**: `<external axioms, target layout/rustc assumptions, unverified boundaries>`
- **Failed / Bugs Found**: `<any failing obligations or UB counterexamples>`
- **Out-of-Scope Boundaries**: `<FFI, asm!, or unmodeled pointer ops verified instead via Miri/fuzzing>`
```

## 4. Red Flags in a Verification Receipt

Reject or escalate immediately if you see:
- `sorry` or unintended `axiom` entries sneaking into the Lean 4 proof (weakens the proof into an assumption).
- Spec vacuously satisfied because preconditions are contradictory (`False -> anything`).
- Verified helper function whose caller passes unvalidated raw FFI inputs across an unverified boundary.

## 5. Complementary Verification Matrix (Covering Anneal's Alpha Gaps)

| Code Category | Primary Verifier | Secondary Verifier |
| :--- | :--- | :--- |
| Scalar arithmetic, bit-packing, state transitions, safe-by-contract kernels | **Google Anneal (`cargo anneal verify`)** | `proptest` / `kani` |
| Experimental raw-pointer / slice indexing invariants | **Anneal (experimental profile)** + **Miri** | `cargo-fuzz` + manual `// SAFETY:` proof |
| `extern "C"` FFI shims (`PyO3`, `napi-rs`, `cgo`, `JNI`, `magnus`) | Manual soundness proof + `catch_unwind` + `cargo-fuzz` | Sanitizers (`ASan` / `UBSan` on C side) |
| Inline assembly (`core::arch::asm!`) / SIMD intrinsics | Manual ISA/ABI review + differential tests against scalar reference | Hardware test matrix |
