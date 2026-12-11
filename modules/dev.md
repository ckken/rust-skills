# Module: Production Rust R&D & Performance

Build maintainable, idiomatic, high-performance Rust crates, services, and CLIs from day one without borrow-checker thrashing or premature `unsafe`.

## 1. Design Before Typing (`Types -> Traits -> Implementation`)

1. **Workspace & Crate Topology**:
   - Separate pure domain logic (`*-core`, minimal deps) from I/O adapters (`*-infra`: HTTP/DB/CLI) and FFI layers (`*-ffi`).
   - Isolate any unavoidable `unsafe` into a tiny leaf module/crate with a sound safe facade.
2. **Model Invariants in Types**:
   - Parse, don't validate (Newtypes, `NonZeroUsize`, Typestate machines).
   - Replace raw `bool` flags with explicit domain enums (`clippy.toml`: `max-fn-params-bools = 0`).
3. **Layer Errors Cleanly**:
   - Libraries: strongly typed `#[derive(thiserror::Error)]` enums + `pub type Result<T> = std::result::Result<T, Error>;`.
   - Binaries (CLIs/services): `anyhow::Result` or `color_eyre::Result` with `.with_context(...)` at boundaries.
4. **Plan Ownership Flow Upfront**:
   - Accept borrowed views (`&str`, `&[T]`, `impl AsRef<Path>`) in inputs; avoid `.clone()` carpet bombing in hot paths.

## 2. Implementation Standards

- **Zero Production Panics**: Replace `vec[i]` with `.get(i).ok_or(...)?`; ban `.unwrap()`/`.expect()` in production paths; use `TryFrom` / `checked_*` / `saturating_*` for fallible integer conversions.
- **Async & Concurrency Discipline**:
  - Never hold `std::sync::Mutex` / `RwLock` guards across `.await`.
  - Keep `tokio::select!` arms cancellation-safe.
  - Offload CPU-heavy loops (`>100µs`) to `tokio::task::spawn_blocking` or `rayon`.
  - Bound all channels (`mpsc::channel(capacity)`) for backpressure.
- **Minimal Dependency Surface**: Trim default features (`default-features = false`) on large crates (`tokio`, `reqwest`, `serde`).

## 3. Testing Pyramid

1. **Unit Tests (`#[cfg(test)]`)**: Boundary inputs, empty cases, error variants.
2. **Doc-Tests**: Executable examples on public APIs.
3. **Property Tests (`proptest`)**: Round-trip codec invariants and panic-freedom on arbitrary input.
4. **Integration Tests (`tests/`)**: Public crate contract end-to-end.

## 4. Measure-First Performance Workflow

1. **Benchmark Baseline**: Capture numbers with `criterion` / `divan` in `benches/`.
2. **Profile**: Locate actual hotspots with `cargo flamegraph`, `samply`, or `dhat`.
3. **Safe Optimizations First**: Pre-allocate (`Vec::with_capacity`), reuse buffers, use `Cow<'_, str>` / `bytes::Bytes`, switch hashers (`AHash`/`FxHash`), leverage slice iterators so LLVM elides bounds checks.
4. **Re-Benchmark & Gate**: Prove improvement on benchmarks; if `unsafe` is truly required, follow [./unsafe-verify.md](./unsafe-verify.md); finish with [./engineering-gates.md](./engineering-gates.md).

## References

- [../references/type-driven-design.md](../references/type-driven-design.md)
- [../references/idiomatic-patterns.md](../references/idiomatic-patterns.md)
