# Multi-Language FFI Bridge Matrix & Semantic Traps

Reference for `rust-migrate` when bridging legacy runtimes into Rust without downtime.

## 1. Host Language -> Rust Bridge Selection

| Source Language | Primary Rust Bridge | Build / Packaging Tool | Best Boundary Strategy |
| :--- | :--- | :--- | :--- |
| **Python** | `PyO3` | `maturin` | Release the GIL (`py.allow_threads`) for CPU-heavy blocks; pass `numpy` / buffer views (`PyReadonlyArray`) instead of Python lists of dicts |
| **TypeScript / JS** | `napi-rs` (Node) / `wasm-bindgen` (Web/Edge) | `@napi-rs/cli` / `wasm-pack` | Pass `Buffer` / `Uint8Array` slices or batched arrays; use `AsyncTask` for CPU work so the Node event loop stays unblocked |
| **Go** | `cgo` (`extern "C"` cdylib/staticlib) | `cbindgen` + Cargo | Batch calls to amortize `cgo` call overhead (~40–80ns/call); pass explicit `(ptr, len)` byte buffers and pre-allocated output buffers |
| **Java** | `JNI` (`jni` crate) or Panama FFM (JDK 22+) | Cargo + Maven/Gradle | Avoid per-object JNI field lookups inside loops; serialize batches via `ByteBuffer.allocateDirect` (zero-copy) |
| **Ruby** | `magnus` | `rb-sys` / Rake | Batch array/string transforms; guard GC-managed Ruby values carefully and never store raw `Value` across threads |
| **C / C++** | `extern "C"` / `cxx` | `cbindgen` / `cxx-build` | Prefer `cxx` for safe C++ interop; never unwind Rust panics across `extern "C"` (`catch_unwind` at every boundary) |

## 2. High-Frequency Semantic Traps (Where Parity Breaks!)

Always test these explicitly in `record` / `diff`:

1. **String Encoding**:
   - JS / Java use **UTF-16** code units (`.length`, `.slice()`).
   - Python 3 uses **Unicode scalar code points** (`len(s)`).
   - Rust `str` uses **UTF-8 bytes** (`s.len()` is bytes, `s.chars().count()` is scalars).
   - *Trap*: Emoji or CJK slicing will diverge unless index units match the source language's contract.
2. **Integer Overflow & Modulo**:
   - Python has arbitrary-precision ints and floored division (`-7 // 2 == -4`, `-7 % 2 == 1`).
   - Rust uses fixed-width integers (panic in debug / wrap in release) and truncated division (`-7 / 2 == -3`, `-7 % 2 == -1`); use `.div_euclid()` / `.rem_euclid()` or `num-bigint` when matching Python.
   - JS `Number` is IEEE-754 `f64` (safe integer limit `2^53 - 1`, bitwise ops truncate to `i32`).
3. **Null / Nil / Undefined / Empty**:
   - Go distinguishes `nil` slice vs empty `[]T{}` in JSON marshaling (`null` vs `[]`).
   - JS distinguishes `undefined` vs `null` vs missing object key.
4. **Floating Point & Ordering**:
   - `NaN != NaN`, `-0.0 == 0.0`, JSON number formatting (`1.0` vs `1`).
   - Hash map iteration order is randomized in Go and Rust; sort keys when comparing serialized outputs.
5. **FFI Panic Boundary**:
   - Unwinding a Rust panic across `extern "C"` is **Undefined Behavior**. Always wrap FFI entrypoints in `std::panic::catch_unwind` and translate errors into host-language exceptions or error codes.

## 3. Crossing-Cost Rule of Thumb (`codegen_batch`)

If a ported function takes `< 1 µs` per call and is invoked inside a hot host loop (`100k+` iterations), per-call FFI marshaling can make Rust **slower** than the original code. Lift the enclosing loop into Rust as a batch function so data crosses the FFI boundary **once** and executes natively across cores.
