#!/usr/bin/env bash
set -euo pipefail

# rust-gate.sh — Four Iron Gates runner for Rust projects
# Runs Doctor -> Fmt & Clippy -> Dependency Audit -> Tests sequentially.
# Never silently skips missing tools: marks them explicitly as DEGRADED.

PROJECT_DIR="${1:-.}"
STRICT_DEGRADED="${RUST_GATE_STRICT:-0}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -d "$PROJECT_DIR" ]]; then
  echo "[ERROR] Directory not found: $PROJECT_DIR" >&2
  exit 1
fi

cd "$PROJECT_DIR"

if [[ ! -f "Cargo.toml" ]]; then
  echo "[ERROR] No Cargo.toml in $(pwd). Cannot run Rust quality gates." >&2
  exit 1
fi

G1_STATUS="PENDING"
G2_FMT_STATUS="PENDING"
G2_CLIPPY_STATUS="PENDING"
G3_DENY_STATUS="PENDING"
G4_TEST_STATUS="PENDING"
G4_DOC_STATUS="PENDING"

FAILED=0
DEGRADED=0

echo "============================================================"
echo "  Rust Engineering Four Iron Gates: $(pwd)"
echo "============================================================"

# --- GATE 1: Environment & Build Hygiene ---
echo ""
echo ">>> [Gate 1/4] Environment & Build Hygiene"
set +e
bash "$SCRIPT_DIR/rust-doctor.sh" "$(pwd)"
DOC_RC=$?
set -e
if [[ "$DOC_RC" -eq 0 ]]; then
  G1_STATUS="PASS"
else
  G1_STATUS="FAIL (exit $DOC_RC)"
  FAILED=1
fi

# --- GATE 2: Static & Lint Ironclad ---
echo ""
echo ">>> [Gate 2/4] Static Formatting & Clippy Lints"
if cargo fmt --version >/dev/null 2>&1; then
  if cargo fmt --all -- --check; then
    G2_FMT_STATUS="PASS"
  else
    G2_FMT_STATUS="FAIL"
    FAILED=1
  fi
else
  G2_FMT_STATUS="DEGRADED (rustfmt not installed)"
  DEGRADED=1
fi

if cargo clippy --version >/dev/null 2>&1; then
  if cargo clippy --all-targets --all-features -- -D warnings; then
    G2_CLIPPY_STATUS="PASS"
  else
    G2_CLIPPY_STATUS="FAIL"
    FAILED=1
  fi
else
  G2_CLIPPY_STATUS="DEGRADED (clippy not installed)"
  DEGRADED=1
fi

# --- GATE 3: Dependency & Supply-Chain Audit ---
echo ""
echo ">>> [Gate 3/4] Dependency & Supply-Chain Audit"
if command -v cargo-deny >/dev/null 2>&1; then
  if [[ -f "deny.toml" ]]; then
    if cargo deny check; then
      G3_DENY_STATUS="PASS"
    else
      G3_DENY_STATUS="FAIL"
      FAILED=1
    fi
  else
    G3_DENY_STATUS="DEGRADED (deny.toml missing)"
    DEGRADED=1
  fi
else
  G3_DENY_STATUS="DEGRADED (cargo-deny not installed)"
  DEGRADED=1
fi

# --- GATE 4: Verification & Anti-Degradation ---
echo ""
echo ">>> [Gate 4/4] Test Suite & Doc-Tests"
if command -v cargo-nextest >/dev/null 2>&1; then
  if cargo nextest run --all-features; then
    G4_TEST_STATUS="PASS (nextest)"
  else
    G4_TEST_STATUS="FAIL (nextest)"
    FAILED=1
  fi
else
  if cargo test --all-targets --all-features; then
    G4_TEST_STATUS="PASS (cargo test)"
  else
    G4_TEST_STATUS="FAIL (cargo test)"
    FAILED=1
  fi
fi

if cargo test --doc --all-features; then
  G4_DOC_STATUS="PASS"
else
  G4_DOC_STATUS="FAIL"
  FAILED=1
fi

# --- SUMMARY REPORT ---
echo ""
echo "============================================================"
echo "  FOUR IRON GATES RECEIPT"
echo "============================================================"
printf "  Gate 1 (Env Hygiene)     : %s\n" "$G1_STATUS"
printf "  Gate 2a (cargo fmt)      : %s\n" "$G2_FMT_STATUS"
printf "  Gate 2b (cargo clippy)   : %s\n" "$G2_CLIPPY_STATUS"
printf "  Gate 3 (cargo deny)      : %s\n" "$G3_DENY_STATUS"
printf "  Gate 4a (unit/integ)     : %s\n" "$G4_TEST_STATUS"
printf "  Gate 4b (doc-tests)      : %s\n" "$G4_DOC_STATUS"
echo "============================================================"

if [[ "$FAILED" -ne 0 ]]; then
  echo "RESULT: FAILED — Fix failing gates before claiming completion."
  exit 1
fi

if [[ "$DEGRADED" -ne 0 ]]; then
  echo "RESULT: DEGRADED — Some gates could not run (missing tools/configs). Report explicitly!"
  if [[ "$STRICT_DEGRADED" == "1" ]]; then
    exit 3
  fi
  exit 0
fi

echo "RESULT: ALL GATES PASSED"
exit 0
