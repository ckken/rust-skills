# Module: Unsafe Rust Audit & Formal Verification (Miri + Google Anneal / Lean 4)

Treat every `unsafe` block as guilty of Undefined Behavior (UB) until minimized, encapsulated, documented, tested under Miri, and—where in scope—formally verified with **Google Anneal (`cargo anneal verify`) + Lean 4**.

## 6-Step Defense-in-Depth Loop

```text
Minimize -> Encapsulate -> Document (// SAFETY:) -> Miri Test -> Anneal Verify (Lean 4) -> Receipt & TCB Audit
```

### Step 1: Minimize or Eliminate `unsafe`
1. Prefer safe Rust (`chunks_exact`, `split_at_mut`, `bytemuck`, `zerocopy`).
2. Keep performance-motivated `unsafe` only with `criterion` benchmark proof.
3. Shrink every `unsafe` block to the smallest single operation (`clippy::multiple_unsafe_ops_per_block`).

### Step 2: Encapsulate Behind a Sound Safe Abstraction
1. Confine `unsafe` to a private module or leaf crate.
2. Guarantee **soundness**: no sequence of safe calls with valid Rust arguments may ever trigger UB.
3. If callers must uphold invariants, expose an `unsafe fn`—never disguise it as safe.

### Step 3: Write Complete `# Safety` & `// SAFETY:` Proofs
Follow [../references/safety-comment-standard.md](../references/safety-comment-standard.md):
- Every `unsafe fn` / `unsafe trait` requires a `/// # Safety` doc section.
- Every `unsafe {}` block requires a `// SAFETY:` comment discharging every precondition (non-null, alignment, provenance, initialization, aliasing, lifetime, panic safety).

### Step 4: Dynamic UB Detection with Miri
```bash
MIRIFLAGS="-Zmiri-strict-provenance -Zmiri-symbolic-alignment-check" \
  cargo +nightly miri test -- <target_module>
```
If Miri is unavailable, report `Miri: DEGRADED (not installed)` explicitly.

### Step 5: Formal Verification with Google Anneal + Lean 4
When verifying `unsafe` invariants or critical functional contracts with **Google Anneal** (Apache 2.0):
1. **Respect Alpha Scope Boundaries**:
   - Default profile targets pointer-free scalar subsets, with experimental expansion to raw pointers and slices.
   - **Out of scope in current Alpha**: **FFI (`extern "C"`)** and **inline assembly (`asm!`)** are NOT verified by Anneal. Cover those via `catch_unwind`, Miri (where supported), fuzzing (`cargo-fuzz`), and manual soundness proofs.
2. **Prepare the Three Inputs** (see [../references/anneal-lean4-workflow.md](../references/anneal-lean4-workflow.md)):
   - **Rust target code** (MIR, target layout & flags captured by `cargo anneal verify`)
   - **Formal specification** (external **Lean 4** module)
   - **Lean 4 proof** (tactics run in sandboxes; final proof checked by Lean 4's small trusted kernel)
3. **Run Verification**:
   ```bash
   cargo anneal verify
   ```

### Step 6: Inspect the Verification Receipt & TCB Audit Log
Always summarize Anneal's **Verification Receipt** and **TCB Audit Log** in three buckets:
- **Proven**: Machine-checked by Lean 4's trusted kernel against the mechanized MIR semantics model.
- **Assumed / TCB**: External axioms, compiler/layout assumptions, or unmodeled boundaries — audit carefully; never claim assumed items are proven.
- **Failed / Bug Found**: Proof obligation failed or UB path found — treat as a real defect and fix before re-running.

Remind the user honestly that passing an Alpha Anneal run is a high-signal bug finder and contract verifier, not an unconditional guarantee over unmodeled features, FFI, or `asm!`.

## References

- [../references/anneal-lean4-workflow.md](../references/anneal-lean4-workflow.md)
- [../references/safety-comment-standard.md](../references/safety-comment-standard.md)
