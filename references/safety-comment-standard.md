# Rust `# Safety` & `// SAFETY:` Contract Standard

Every `unsafe` item reviewed or authored under `modules/unsafe-verify.md` must satisfy these exact checklists.

## 1. Raw Pointer Dereference / `slice::from_raw_parts`

Every `// SAFETY:` block MUST explicitly prove all 6 invariants (remember: checking `ptr.is_null()` and `len <= isize::MAX` is **necessary** but **never sufficient**—those runtime checks cannot prove allocation origin, bounds, initialization, aliasing, or lifetime!):

1. **Non-null & Aligned**: Pointer is non-null (or dangling-aligned when `len == 0`) and properly aligned for `T`.
2. **Single Allocation & Non-Wrapping Range**: Points to `len * size_of::<T>()` contiguous bytes within a **single allocated object** without wrapping around the address space (`len * size_of::<T>() <= isize::MAX as usize`).
3. **Initialized**: Every element in the range holds a valid initialized bit-pattern for `T` (or uses `MaybeUninit<T>`).
4. **Aliasing (Stacked / Tree Borrows)**: For `&T`, no mutation occurs through any pointer for the entire lifetime `'a`; for `&mut T`, access is completely exclusive for `'a`.
5. **Lifetime Soundness**: The backing allocation outlives `'a`.
6. **Panic Safety**: If a panic unwinds mid-mutation, invariants remain intact so `Drop` never reads uninitialized memory or double-frees.

### Template

```rust
/// Interprets a raw pointer and length as an immutable byte slice.
///
/// # Safety
/// - If `len > 0`, `ptr` must be non-null and valid for reads of `len` contiguous
///   initialized bytes within a single allocated object that does not wrap around
///   the address space.
/// - If `len == 0`, `ptr` must be non-null and well-aligned (alignment of `u8` is 1).
/// - The memory range `[ptr, ptr + len)` must not be mutated through any pointer
///   for the entire lifetime `'a`, and the allocation must outlive `'a`.
/// - `len` must not exceed `isize::MAX as usize`.
pub unsafe fn view_bytes<'a>(ptr: *const u8, len: usize) -> &'a [u8] {
    // SAFETY: Caller guarantees all `slice::from_raw_parts` preconditions above:
    // non-null, single-allocation non-wrapping extent of `len` initialized `u8`
    // bytes (`align_of::<u8>() == 1`), immutability and liveness over `'a`, and
    // `len <= isize::MAX`.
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
- Before calling `.assume_init()`, prove that **all** fields/elements were initialized on every control-flow path (including early returns and unwinds).

## 4. `extern "C"` FFI Boundary Checklist

- **Rust Panic vs. Foreign Exception**:
  - In modern Rust, a Rust panic reaching a non-unwind `extern "C"` boundary **aborts the process** (avoiding UB, but terminating the host). Wrap FFI entrypoints in `std::panic::catch_unwind` to convert unwinding panics into host error codes/exceptions—and note that `catch_unwind` cannot intercept `panic = "abort"`.
  - A **foreign exception** (e.g., C++ `throw`) unwinding across `extern "C"` into Rust **is Undefined Behavior**—always catch host exceptions on the foreign side before crossing the boundary.
- **Pointer & Extent Validation**: Null and `len <= isize::MAX` checks prevent obvious crashes, **not** invalid provenance, out-of-bounds lengths, uninitialized memory, or dangling lifetimes; document and enforce those caller obligations in `# Safety` and host wrappers.
- **Cross-Allocator Ownership Transfer**: Never free foreign-allocated memory with Rust's allocator (or vice versa). Expose paired `*_new` / `*_free` functions and specify ownership transfer explicitly in the C header/contract.
