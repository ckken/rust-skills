# Idiomatic Rust Patterns & AI Anti-Patterns

Quick architectural reference for `rust-expert` reviews and design decisions.

## Patterns to Enforce

| Concern | Idiomatic Rust Pattern | Why |
| :--- | :--- | :--- |
| Domain validation | **Parse, don't validate** via Newtypes (`struct UserId(u64)`, `NonEmptyString`) | Enforces invariants once at construction; downstream code cannot receive invalid states |
| Lifecycle / state machines | **Typestate pattern** (`Connection<Disconnected>` -> `Connection<Ready>`) | Eliminates runtime state-check bugs at compile time |
| Borrowing vs ownership | Accept `&str`, `&[T]`, `impl AsRef<Path>` in inputs; return owned types or explicit lifetimes | Avoids forcing callers to allocate `.to_string()` / `.to_vec()` |
| Error propagation | `?` operator with domain `#[derive(thiserror::Error)]` enums | Preserves structured error causes and eliminates silent panics |
| Resource cleanup | RAII guards (`Drop`) rather than manual `close()` calls | Guarantees cleanup across early returns and panics |
| Boolean flags | Replace `fn fetch(cached: bool, retry: bool)` with explicit enums (`CachePolicy`, `RetryPolicy`) | Matches `clippy.toml` (`max-fn-params-bools = 0`) and prevents argument-swap bugs |

## Common AI-Generated Rust Anti-Patterns (Reject Immediately)

1. **`.clone()` Carpet Bombing**: Silencing the borrow checker by cloning large structs/vectors in hot loops instead of redesigning lifetimes, borrowing slices, or using `Cow<'_, str>` / `Arc<T>`.
2. **`.unwrap()` / `.expect()` Leakage**: Using `.unwrap()` on I/O, parsing, indexing (`vec[i]`), or lock acquisition in production paths instead of `.get(i)`, `?`, or explicit recovery.
3. **Lock Across `.await`**: Holding a `std::sync::MutexGuard` across an `.await` point (risks deadlocks and non-`Send` futures). Use scoped blocks to drop the lock before awaiting, or `tokio::sync::Mutex` only when truly needed.
4. **Blocking on Async Runtime**: Running heavy CPU work or blocking `std::fs` / `std::thread::sleep` directly inside a Tokio task instead of `tokio::task::spawn_blocking` or `rayon`.
5. **Unjustified `unsafe`**: Reaching for `unsafe` (e.g., `get_unchecked`, raw pointers, `transmute`) without profiling evidence proving bounds checks are a real bottleneck, or without a safe wrapper and `// SAFETY:` proof.
6. **Over-engineered Trait Hierarchies**: Recreating Java/OOP inheritance trees with nested `Arc<Mutex<Box<dyn Trait>>>` when a closed `enum` is faster, simpler, and exhaustively checked by `match`.
