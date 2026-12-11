# Rust `# Safety` & `// SAFETY:` Contract Standard

Every `unsafe` item reviewed or authored under `rust-unsafe-verify` must satisfy these exact checklists.

## 1. Raw Pointer Dereference / `slice::from_raw_parts`

Every `// SAFETY:` block MUST explicitly prove all 6 points:
1. **Non-null & Aligned**: Pointer is non-null and properly aligned for `T`.
2. **Valid for Reads/Writes**: Points to `len * size_of::<T>()` contiguous bytes within a single allocated object (`<= isize::MAX` bytes).
3. **Initialized**: Every element in the range holds a valid bit-pattern for `T` (or uses `MaybeUninit<T>`).
4. **Aliasing (Stacked/Tree Borrows)**: For `&T`, no mutable reference mutates the memory for the entire lifetime `'a`; for `&mut T`, access is completely exclusive.
5. **Lifetime Soundness**: Returned reference lifetime `'a` does not outlive the backing allocation.
6. **Panic Safety**: If a panic occurs midway through mutation, invariants remain valid during unwinding (`Drop` will not read uninitialized memory or double-free).

### Template

```rust
/// Interprets a raw pointer and length as an immutable byte slice.
///
/// # Safety
/// - `ptr` must be non-null and valid for reads of `len` contiguous bytes for lifetime `'a`.
/// - The memory range `[ptr, ptr + len)` must be initialized and not mutated during `'a`.
/// - `len` must not exceed `isize::MAX as usize`.
pub unsafe fn view_bytes<'a>(ptr: *const u8, len: usize) -> &'a [u8] {
    // SAFETY: Caller guarantees non-null, single-allocation validity for `len` initialized
    // bytes, immutability over `'a`, and `len <= isize::MAX` (u8 alignment is 1).
    unsafe { core::slice::from_raw_parts(ptr, len) }
}
```

## 2. `unsafe impl Send` / `unsafe impl Sync`

```rust
// SAFETY:
// - `Send`: `Inner` owns its allocation exclusively; no thread-local state or non-Send handles escape.
// - `Sync`: All shared access to `Inner` is synchronized via `AtomicUsize` with Acquire/Release ordering,
//   preventing data races across threads.
unsafe impl Send for MyHandle {}
unsafe impl Sync for MyHandle {}
```

## 3. `MaybeUninit<T>` Initialization

- Prefer `MaybeUninit::write` over dereferencing `.as_mut_ptr()`.
- Before calling `.assume_init()`, prove that **all** fields/elements were initialized on every control-flow path (including early returns/errors).

## 4. `extern "C"` FFI Boundary Checklist

- Never let a Rust panic unwind across `extern "C"` -> wrap entrypoint in `std::panic::catch_unwind`.
- Never trust foreign pointers or lengths -> check `ptr.is_null()` and bounds before constructing slices.
- Never free foreign-allocated memory with Rust's allocator (or vice versa) -> expose explicit paired `*_new` / `*_free` functions.
