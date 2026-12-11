# Multi-Language FFI Bridge Matrix & Semantic Traps

Reference for `modules/migrate.md` when bridging legacy runtimes into Rust without downtime.

## 1. Host Language -> Rust Bridge Selection

| Source Language | Primary Rust Bridge | Build / Packaging Tool | Best Boundary Strategy |
| :--- | :--- | :--- | :--- |
| **Python** | `PyO3` | `maturin` | Release the GIL via `py.detach(|| ...)` (PyO3 >= 0.26; legacy `allow_threads` on older versions) for CPU-heavy blocks; pass `numpy` / buffer views (`PyReadonlyArray`) instead of Python lists of dicts |
| **TypeScript / JS** | `napi-rs` (Node) / `wasm-bindgen` (Web/Edge) | `@napi-rs/cli` / `wasm-pack` | Pass `Buffer` / `Uint8Array` slices or batched arrays; use `AsyncTask` for CPU work so the Node event loop stays unblocked |
| **Go** | `cgo` (`extern "C"` cdylib/staticlib) | `cbindgen` + Cargo | Measure call-overhead vs payload size; batch calls to amortize `cgo` transition cost and pass explicit `(ptr, len)` byte buffers with caller-owned output buffers |
| **Java** | `JNI` (`jni` crate) or Panama FFM (JDK 22+) | Cargo + Maven/Gradle | Avoid per-object JNI field lookups inside loops; pass batches via `ByteBuffer.allocateDirect` |
| **Ruby** | `magnus` | `rb-sys` / Rake | Batch array/string transforms; guard GC-managed Ruby values carefully and never send raw `Value` across threads |
| **C** | `extern "C"` | `cbindgen` | Keep ABI structs `#[repr(C)]`; validate invariants and document full `# Safety` preconditions |
| **C++** *(manual, not automatic `rust-anything`)* | `cxx` / `extern "C"` | `cxx-build` / `cbindgen` | Prefer `cxx` for safe C++ interop; never let C++ exceptions unwind across an `extern "C"` boundary into Rust |

## 2. High-Frequency Semantic Traps (Where Parity Breaks!)

Always test these explicitly in `record` / `diff`:

1. **String Encoding**:
   - JS / Java use **UTF-16** code units (`.length`, `.slice()`).
   - Python 3 uses **Unicode scalar code points** (`len(s)`).
   - Rust `str` uses **UTF-8 bytes** (`s.len()` is bytes, `s.chars().count()` is scalars).
   - *Trap*: Emoji or CJK slicing will diverge unless index units match the source language's contract.
2. **Integer Overflow, Division & Modulo (Including Negative Divisors!)**:
   - Python has arbitrary-precision ints and floored division/modulo where the **remainder takes the sign of the divisor**:
     - `-7 % 2 == 1` AND `7 % -2 == -1`!
   - Rust's `%` is truncated (`-7 % 2 == -1`), while `.rem_euclid()` is **always non-negative** (`7i64.rem_euclid(-2) == 1`, which DIFFERS from Python's `-1`!).
   - *Rule*: Add explicit negative-divisor differential test cases and implement Python's exact floored-div/mod helper (or `num-bigint`) when matching Python.
   - JS `Number` is IEEE-754 `f64` (safe integer limit `2^53 - 1`, bitwise ops truncate to `i32`).
3. **Null / Nil / Undefined / Empty**:
   - Go distinguishes `nil` slice vs empty `[]T{}` in JSON marshaling (`null` vs `[]`).
   - JS distinguishes `undefined` vs `null` vs missing object key.
4. **Floating Point, BigInts & Serialization**:
   - Plain JSON drops `NaN`, `±Infinity`, `-0.0` vs `0.0`, and loses precision on large integers. Use reversible tagged encoding in manual parity harnesses.
   - Hash map iteration order is randomized in Go and Rust; canonicalize key ordering before diffing.
5. **FFI Exception & Panic Boundary**:
   - In modern Rust, a Rust panic unwinding across a non-unwind `extern "C"` boundary **aborts the process** (safe from UB, still crashes the host process); meanwhile, a **foreign exception** (e.g., C++ `throw`) unwinding into Rust across `extern "C"` **is Undefined Behavior**.
   - Catch foreign exceptions on the host side before crossing into Rust; on the Rust side, wrap entrypoints in `std::panic::catch_unwind` to convert unwinding panics into host errors (note: `catch_unwind` does not intercept `panic = "abort"`).

## 3. Measure-Driven Boundary Batching (`--batch`)

Per-call FFI marshaling overhead can outweigh Rust speedups on tiny per-element functions invoked in tight host loops. Benchmark both single-item and batched APIs; when call overhead dominates, lift the enclosing loop into Rust (`--batch` where supported) so data crosses the boundary **once** and runs natively across cores.
