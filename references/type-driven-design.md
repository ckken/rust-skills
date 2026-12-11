# Type-Driven Design, Error Layering & Async Safety

Concrete, compiler-verified templates for `modules/dev.md`.

## 1. Parse, Don't Validate (Newtype)

```rust
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct NonEmptySlug(String);

#[derive(Debug, thiserror::Error)]
pub enum SlugError {
    #[error("slug must not be empty")]
    Empty,
    #[error("slug contains invalid character: {0:?}")]
    InvalidChar(char),
}

impl TryFrom<String> for NonEmptySlug {
    type Error = SlugError;

    fn try_from(raw: String) -> Result<Self, Self::Error> {
        if raw.is_empty() {
            return Err(SlugError::Empty);
        }
        if let Some(ch) = raw.chars().find(|c| !c.is_ascii_alphanumeric() && *c != '-') {
            return Err(SlugError::InvalidChar(ch));
        }
        Ok(Self(raw))
    }
}

impl NonEmptySlug {
    pub fn as_str(&self) -> &str {
        &self.0
    }
}
```

## 2. Typestate for Protocol / Lifecycle Ordering

```rust
use std::marker::PhantomData;

pub struct Unauthenticated;
pub struct Authenticated;

pub struct Session<State> {
    endpoint: String,
    token: Option<String>,
    _state: PhantomData<State>,
}

impl Session<Unauthenticated> {
    pub fn new(endpoint: impl Into<String>) -> Self {
        Self { endpoint: endpoint.into(), token: None, _state: PhantomData }
    }

    pub fn authenticate(self, token: String) -> Session<Authenticated> {
        Session { endpoint: self.endpoint, token: Some(token), _state: PhantomData }
    }
}

impl Session<Authenticated> {
    // Explicit distinct lifetimes because the tuple borrows from both `self` and `sql`.
    pub fn query<'session, 'sql>(&'session self, sql: &'sql str) -> (&'session str, &'sql str) {
        // Cannot be called before authenticate() — enforced at compile time.
        (&self.endpoint, sql)
    }

    pub fn token(&self) -> Option<&str> {
        self.token.as_deref()
    }
}
```

## 3. Avoid Holding Locks Across `.await`

```rust
use std::sync::{Arc, Mutex};

async fn update_and_notify(state: Arc<Mutex<Vec<String>>>, item: String) {
    let snapshot_len = {
        let mut guard = state.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
        guard.push(item);
        guard.len()
    }; // Guard is dropped BEFORE awaiting.

    send_metric(snapshot_len).await;
}

async fn send_metric(_len: usize) {}
```

## 4. Cancellation-Safe `tokio::select!` Rule

When writing a loop with `tokio::select!`:
- Keep partial state in a buffer outside the future (e.g., `bytes::BytesMut`) instead of awaiting multi-step read+write futures that lose progress if another branch fires first.
- Prefer genuinely cancellation-safe primitives inside `select!` arms, such as `tokio::sync::mpsc::Receiver::recv` and `tokio::io::AsyncReadExt::read_buf`.
- **Beware `tokio::sync::Notify::notified()`**: Dropping a `Notified` future inside `select!` loses your waiter's FIFO queue position (Tokio docs explicitly flag this as **not** cancel-safe for queue preservation). If you need to wait on `Notify` inside a `select!` loop, create and `tokio::pin!` the `notified()` future **outside** the loop and poll `&mut notified` across iterations until it completes.
