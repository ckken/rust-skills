# Module: Unsafe Rust Audit & Formal Verification (Miri + Google Anneal / Lean 4)

Treat every `unsafe` block as guilty of Undefined Behavior (UB) until minimized, encapsulated, documented, tested under Miri, and—where in scope—formally verified with **Google Anneal** + **Lean 4**.

## 6-Step Defense-in-Depth Loop

```text
Minimize -> Encapsulate -> Document (// SAFETY:) -> Miri Test -> Anneal Precheck & Verify (Lean 4) -> Receipt & TCB Audit
```

### Step 1: Minimize or Eliminate `unsafe`
1. Prefer safe Rust (`chunks_exact`, `split_at_mut`, `bytemuck`, `zerocopy`).
2. Keep performance-motivated `unsafe` only with `criterion` benchmark proof.
3. Shrink every `unsafe` block to the smallest single operation (`clippy::multiple_unsafe_ops_per_block`) and enable `unsafe_op_in_unsafe_fn = "deny"`.

### Step 2: Encapsulate Behind a Sound Safe Abstraction
1. Confine `unsafe` to a private module or dedicated leaf crate.
2. Guarantee **soundness**: no sequence of safe calls with valid Rust arguments may ever trigger UB.
3. If callers must uphold invariants (provenance, alignment, allocation extent, aliasing, initialization, lifetime), expose an `unsafe fn`—never disguise it as safe.

### Step 3: Write Complete `# Safety` & `// SAFETY:` Proofs
Follow [../references/safety-comment-standard.md](../references/safety-comment-standard.md):
- Every `unsafe fn` / `unsafe trait` requires a `/// # Safety` doc section stating every caller obligation.
- Every `unsafe {}` block requires a `// SAFETY:` comment discharging each precondition (remember: null + length checks alone are **never** sufficient for `slice::from_raw_parts`).

### Step 4: Dynamic UB Detection with Miri
Pin/record the nightly toolchain version and confirm **`> 0` tests actually executed** (never let a misspelled test filter pass silently with `0 passed`):

```bash
rustc +nightly --version
MIRIFLAGS="-Zmiri-strict-provenance -Zmiri-symbolic-alignment-check" \
  cargo +nightly miri test --workspace -- <test_filter>
```

- Remember: `-Zmiri-strict-provenance` and `-Zmiri-symbolic-alignment-check` only check **paths actually executed** by tests; combine with property/fuzz inputs for edge coverage.
- If Miri is unavailable, report `Miri: DEGRADED (not installed)` explicitly.

### Step 5: Google Anneal + Lean 4 Precheck & Verification

**Mandatory Precheck Before Running Anneal (Alpha)**:
1. Record Anneal version, host platform, selected profile, and target crate manifest.
2. **Check known Alpha manifest incompatibilities**: Google Anneal's Cargo manifest shortcut (`docs/alpha.md`) rejects manifests with `[lints]`, `[workspace.lints]`, and common `.cargo/config.toml` `[build]` settings!
   - If the crate is directly compatible: follow Anneal's upstream initialization and explicit proof/request flow (`cargo anneal ...` per installed version's CLI help).
   - If the main production crate uses `[lints]` / `[workspace.lints]` (from `engineering-gates.md`): extract the target pure/unsafe kernel into an **isolated verification fixture crate** (without unsupported manifest sections), bind the fixture source & SHA-256 digest to the exact source commit, and explicitly scope the receipt to that fixture and named functions.
   - If the target uses unsupported features (**FFI `extern "C"`**, **inline assembly `asm!`**, or unmodeled language/profile constructs): do **not** force a bogus run—report `Anneal: DEGRADED/UNSUPPORTED (out of Alpha scope)` and cover with Miri, `cargo-fuzz`, sanitizers, and manual soundness proof.

See [../references/anneal-lean4-workflow.md](../references/anneal-lean4-workflow.md) for preparing the three inputs (Rust MIR target, external Lean 4 spec, Lean 4 proof) and capturing the JSON receipt.

### Step 6: Receipt & TCB Audit (Honest Six-State Classification)

Never collapse proof failure into "confirmed Rust bug"—classify every verification item accurately:

| Receipt State | Meaning | Action |
| :--- | :--- | :--- |
| **Proven** | Machine-checked by Lean 4's trusted kernel against the mechanized MIR semantics model | Record exact functions, profile & commit/digest |
| **Assumed / TCB** | Relies on external axioms, compiler/layout assumptions, or taint entries | Audit every assumption; never present as unconditionally proven |
| **Counterexample / Confirmed Bug** | Reproducible UB path or violated postcondition confirmed | Fix Rust code (or wrong spec) and re-verify |
| **Unproven / Incomplete Proof** | Tactics timed out, `sorry` present, or spec incomplete | Treat as unverified (not proven, not necessarily a code bug) |
| **Out-of-Scope** | FFI, `asm!`, or constructs outside the selected Anneal Alpha profile | Explicitly state fallback verification (Miri / fuzzing / manual proof) |
| **Blocked (Tool / Env)** | Anneal missing, unsupported manifest/host, or toolchain error | Report `DEGRADED/BLOCKED` with exact error |

## References

- [../references/anneal-lean4-workflow.md](../references/anneal-lean4-workflow.md)
- [../references/safety-comment-standard.md](../references/safety-comment-standard.md)
