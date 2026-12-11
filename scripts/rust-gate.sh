#!/usr/bin/env bash
set -euo pipefail

# rust-gate.sh — Four Iron Gates runner for Rust workspaces & single crates.
# Portable across macOS Bash 3.2 and GNU Linux Bash.
#
# Key guarantees:
# - Resolves workspace members via `cargo metadata --no-deps` so non-default
#   workspace members are never silently skipped.
# - Short-circuits Cargo gates and preserves exit code 2 if Doctor detects a
#   stacked RUSTC_WRAPPER conflict.
# - Verifies effective strict lint policy per covered member (marks DEGRADED
#   when required rules are missing or not inherited).
# - Detects library targets before running `cargo test --doc` (reports N/A on
#   pure binary crates instead of false failure).
# - Never silently skips missing tools/configs: marks DEGRADED explicitly.
#
# Exit codes:
#   0 = All gates passed (or DEGRADED when strict mode is off)
#   1 = One or more gates failed
#   2 = Blocked by Gate 1 wrapper conflict
#   3 = DEGRADED in strict mode (--strict or RUST_GATE_STRICT=1)

usage() {
  cat <<'EOF'
Usage: rust-gate.sh [OPTIONS] [PROJECT_DIR]

Options:
  --workspace                Check all workspace members (default in workspaces)
  --package <name>           Restrict checks to a single package
  --features <list>          Pass --features <list> instead of --all-features
  --no-default-features      Pass --no-default-features (combinable with --features)
  --default-features         Use default features instead of --all-features
  --target <triple>          Pass --target <triple> to clippy/test
  --deny-config <path>       Explicit path to deny.toml
  --strict                   Exit 3 if any gate is DEGRADED (same as RUST_GATE_STRICT=1)
  -h, --help                 Show this help
EOF
}

PROJECT_DIR="."
SCOPE_MODE="${RUST_GATE_SCOPE:-auto}"
TARGET_PACKAGE="${RUST_GATE_PACKAGE:-}"
FEATURE_MODE="all"
CUSTOM_FEATURES="${RUST_GATE_FEATURES:-}"
NO_DEFAULT_FEATURES=0
TARGET_TRIPLE="${RUST_GATE_TARGET:-}"
DENY_CONFIG="${RUST_GATE_DENY_CONFIG:-}"
STRICT_DEGRADED="${RUST_GATE_STRICT:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --workspace)
      SCOPE_MODE="workspace"
      shift
      ;;
    --package)
      SCOPE_MODE="package"
      TARGET_PACKAGE="${2:-}"
      shift 2
      ;;
    --features)
      FEATURE_MODE="custom"
      CUSTOM_FEATURES="${2:-}"
      shift 2
      ;;
    --no-default-features)
      FEATURE_MODE="custom"
      NO_DEFAULT_FEATURES=1
      shift
      ;;
    --default-features)
      FEATURE_MODE="default"
      shift
      ;;
    --target)
      TARGET_TRIPLE="${2:-}"
      shift 2
      ;;
    --deny-config)
      DENY_CONFIG="${2:-}"
      shift 2
      ;;
    --strict)
      STRICT_DEGRADED="1"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "[ERROR] Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      PROJECT_DIR="$1"
      shift
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -d "$PROJECT_DIR" ]]; then
  echo "[ERROR] Directory not found: $PROJECT_DIR" >&2
  exit 1
fi

cd "$PROJECT_DIR"
ABS_PROJECT_DIR="$(pwd)"

if [[ ! -f "Cargo.toml" ]]; then
  echo "[ERROR] No Cargo.toml in $ABS_PROJECT_DIR. Cannot run Rust quality gates." >&2
  exit 1
fi

G1_STATUS="PENDING"
G2_FMT_STATUS="PENDING"
G2_CLIPPY_STATUS="PENDING"
G2_POLICY_STATUS="PENDING"
G3_DENY_STATUS="PENDING"
G4_TEST_STATUS="PENDING"
G4_DOC_STATUS="PENDING"

FAILED=0
DEGRADED=0
BLOCKED_EXIT=0

echo "============================================================"
echo "  Rust Engineering Four Iron Gates: $ABS_PROJECT_DIR"
echo "============================================================"

# ---------------------------------------------------------------------------
# GATE 1: Environment & Build Hygiene (Doctor)
# ---------------------------------------------------------------------------
echo ""
echo ">>> [Gate 1/4] Environment & Build Hygiene"
set +e
DOCTOR_OUT="$(bash "$SCRIPT_DIR/rust-doctor.sh" "$ABS_PROJECT_DIR" 2>&1)"
DOC_RC=$?
set -e
printf '%s\n' "$DOCTOR_OUT"

if [[ "$DOC_RC" -eq 0 ]]; then
  G1_STATUS="PASS"
elif [[ "$DOC_RC" -eq 2 ]]; then
  G1_STATUS="FAIL (BLOCKED: wrapper conflict, exit 2)"
  G2_FMT_STATUS="SKIPPED (blocked by Gate 1)"
  G2_CLIPPY_STATUS="SKIPPED (blocked by Gate 1)"
  G2_POLICY_STATUS="SKIPPED (blocked by Gate 1)"
  G3_DENY_STATUS="SKIPPED (blocked by Gate 1)"
  G4_TEST_STATUS="SKIPPED (blocked by Gate 1)"
  G4_DOC_STATUS="SKIPPED (blocked by Gate 1)"
  BLOCKED_EXIT=2
else
  G1_STATUS="FAIL (exit $DOC_RC)"
  FAILED=1
fi

# Short-circuit immediately if Gate 1 returned wrapper conflict (exit 2)
if [[ "$BLOCKED_EXIT" -ne 0 ]]; then
  echo ""
  echo "============================================================"
  echo "  FOUR IRON GATES RECEIPT"
  echo "============================================================"
  printf "  Gate 1  (Env Hygiene)      : %s\n" "$G1_STATUS"
  printf "  Gate 2a (cargo fmt)        : %s\n" "$G2_FMT_STATUS"
  printf "  Gate 2b (cargo clippy)     : %s\n" "$G2_CLIPPY_STATUS"
  printf "  Gate 2c (lint policy)      : %s\n" "$G2_POLICY_STATUS"
  printf "  Gate 3  (cargo deny)       : %s\n" "$G3_DENY_STATUS"
  printf "  Gate 4a (unit/integ tests) : %s\n" "$G4_TEST_STATUS"
  printf "  Gate 4b (doc-tests)        : %s\n" "$G4_DOC_STATUS"
  echo "============================================================"
  echo "RESULT: BLOCKED (exit $BLOCKED_EXIT) — Resolve RUSTC_WRAPPER conflict before running Cargo."
  exit "$BLOCKED_EXIT"
fi

# ---------------------------------------------------------------------------
# Metadata Resolution: Scope, Covered Packages & Library Target Detection
# ---------------------------------------------------------------------------
WS_ROOT="$ABS_PROJECT_DIR"
COVERED_PKGS="(unknown)"
HAS_DOCTEST_TARGET="unknown"
IS_WORKSPACE=0

if command -v cargo >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
  if META_JSON="$(cargo metadata --no-deps --format-version 1 2>/dev/null)"; then
    META_SUMMARY="$(printf '%s' "$META_JSON" | python3 -c '
import json, sys

scope_mode, target_pkg = sys.argv[1], sys.argv[2]
meta = json.loads(sys.stdin.read())
ws_root = meta.get("workspace_root", "")
ws_ids = set(meta.get("workspace_members", []))
members = [p for p in meta.get("packages", []) if p.get("id") in ws_ids]

if scope_mode == "package" and target_pkg:
    selected = [p for p in members if p["name"] == target_pkg]
else:
    selected = members

names = [p["name"] for p in selected]
doctest_kinds = {"lib", "rlib", "dylib", "cdylib", "proc-macro"}
has_doc = 0
for p in selected:
    for t in p.get("targets", []):
        if any(k in doctest_kinds for k in t.get("kind", [])) and t.get("doctest", True):
            has_doc = 1
            break

print(ws_root)
print(len(members))
print(",".join(names) if names else "(none)")
print(has_doc)
' "$SCOPE_MODE" "$TARGET_PACKAGE")"
    WS_ROOT="$(printf '%s\n' "$META_SUMMARY" | sed -n '1p')"
    MEMBER_COUNT="$(printf '%s\n' "$META_SUMMARY" | sed -n '2p')"
    COVERED_PKGS="$(printf '%s\n' "$META_SUMMARY" | sed -n '3p')"
    HAS_DOCTEST_INT="$(printf '%s\n' "$META_SUMMARY" | sed -n '4p')"
    [[ "${MEMBER_COUNT:-0}" -gt 1 ]] && IS_WORKSPACE=1
    [[ "$HAS_DOCTEST_INT" == "1" ]] && HAS_DOCTEST_TARGET="yes" || HAS_DOCTEST_TARGET="no"
  fi
fi

# Build consistent Cargo scope / feature / target argument arrays
SCOPE_ARGS=()
if [[ "$SCOPE_MODE" == "package" && -n "$TARGET_PACKAGE" ]]; then
  SCOPE_ARGS=(-p "$TARGET_PACKAGE")
elif [[ "$SCOPE_MODE" == "workspace" || "$IS_WORKSPACE" -eq 1 ]]; then
  SCOPE_ARGS=(--workspace)
fi

FEATURE_ARGS=()
if [[ "$FEATURE_MODE" == "all" ]]; then
  FEATURE_ARGS=(--all-features)
elif [[ "$FEATURE_MODE" == "custom" ]]; then
  [[ "$NO_DEFAULT_FEATURES" -eq 1 ]] && FEATURE_ARGS+=(--no-default-features)
  [[ -n "$CUSTOM_FEATURES" ]] && FEATURE_ARGS+=(--features "$CUSTOM_FEATURES")
fi

TARGET_ARGS=()
if [[ -n "$TARGET_TRIPLE" ]]; then
  TARGET_ARGS=(--target "$TARGET_TRIPLE")
fi

# ---------------------------------------------------------------------------
# GATE 2: Static Formatting, Clippy & Effective Lint Policy Coverage
# ---------------------------------------------------------------------------
echo ""
echo ">>> [Gate 2/4] Static Formatting, Clippy & Lint Policy"

if command -v rustfmt >/dev/null 2>&1; then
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

if command -v cargo-clippy >/dev/null 2>&1; then
  if cargo clippy ${SCOPE_ARGS[@]+"${SCOPE_ARGS[@]}"} --all-targets ${FEATURE_ARGS[@]+"${FEATURE_ARGS[@]}"} ${TARGET_ARGS[@]+"${TARGET_ARGS[@]}"} -- -D warnings; then
    G2_CLIPPY_STATUS="PASS"
  else
    G2_CLIPPY_STATUS="FAIL"
    FAILED=1
  fi
else
  G2_CLIPPY_STATUS="DEGRADED (clippy not installed)"
  DEGRADED=1
fi

# Check Gate 2c: effective strict lint policy from Doctor output
if printf '%s\n' "$DOCTOR_OUT" | grep -F "[DEGRADED] Package '" >/dev/null 2>&1; then
  G2_POLICY_STATUS="DEGRADED (strict lints missing or not inherited by one or more packages)"
  DEGRADED=1
elif printf '%s\n' "$DOCTOR_OUT" | grep -F "All workspace members enforce required strict lints." >/dev/null 2>&1; then
  G2_POLICY_STATUS="PASS"
else
  G2_POLICY_STATUS="DEGRADED (unable to verify effective per-member lint policy)"
  DEGRADED=1
fi

# ---------------------------------------------------------------------------
# GATE 3: Dependency & Supply-Chain Audit (cargo-deny)
# ---------------------------------------------------------------------------
echo ""
echo ">>> [Gate 3/4] Dependency & Supply-Chain Audit"

RESOLVED_DENY_CFG="$DENY_CONFIG"
if [[ -z "$RESOLVED_DENY_CFG" ]]; then
  if [[ -f "$ABS_PROJECT_DIR/deny.toml" ]]; then
    RESOLVED_DENY_CFG="$ABS_PROJECT_DIR/deny.toml"
  elif [[ -f "$WS_ROOT/deny.toml" ]]; then
    RESOLVED_DENY_CFG="$WS_ROOT/deny.toml"
  fi
fi

if command -v cargo-deny >/dev/null 2>&1; then
  if [[ -n "$RESOLVED_DENY_CFG" && -f "$RESOLVED_DENY_CFG" ]]; then
    DENY_ARGS=(-c "$RESOLVED_DENY_CFG")
    [[ "$FEATURE_MODE" == "all" ]] && DENY_ARGS+=(--all-features)
    [[ "$NO_DEFAULT_FEATURES" -eq 1 ]] && DENY_ARGS+=(--no-default-features)
    [[ -n "$CUSTOM_FEATURES" ]] && DENY_ARGS+=(--features "$CUSTOM_FEATURES")
    if cargo deny ${DENY_ARGS[@]+"${DENY_ARGS[@]}"} check; then
      G3_DENY_STATUS="PASS ($RESOLVED_DENY_CFG)"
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

# ---------------------------------------------------------------------------
# GATE 4: Test Suite & Doc-Tests (consistent scope + executed test count)
# ---------------------------------------------------------------------------
echo ""
echo ">>> [Gate 4/4] Test Suite & Doc-Tests"

TEST_LOG=""
TEST_RC=0
TEST_RUNNER="cargo test"

if command -v cargo-nextest >/dev/null 2>&1; then
  TEST_RUNNER="nextest"
  set +e
  TEST_LOG="$(cargo nextest run ${SCOPE_ARGS[@]+"${SCOPE_ARGS[@]}"} ${FEATURE_ARGS[@]+"${FEATURE_ARGS[@]}"} ${TARGET_ARGS[@]+"${TARGET_ARGS[@]}"} 2>&1)"
  TEST_RC=$?
  set -e
else
  set +e
  TEST_LOG="$(cargo test ${SCOPE_ARGS[@]+"${SCOPE_ARGS[@]}"} --all-targets ${FEATURE_ARGS[@]+"${FEATURE_ARGS[@]}"} ${TARGET_ARGS[@]+"${TARGET_ARGS[@]}"} 2>&1)"
  TEST_RC=$?
  set -e
fi
printf '%s\n' "$TEST_LOG"

if [[ "$TEST_RC" -ne 0 ]]; then
  G4_TEST_STATUS="FAIL ($TEST_RUNNER, exit $TEST_RC)"
  FAILED=1
else
  EXECUTED_COUNT="$(printf '%s\n' "$TEST_LOG" | python3 -c '
import re, sys
txt = sys.stdin.read()
# Match standard cargo test summary lines: "test result: ok. N passed; ..."
total = sum(int(m.group(1)) for m in re.finditer(r"test result: ok\.\s+(\d+)\s+passed", txt))
# Match cargo nextest summary: "Summary [...] N tests run: M passed"
m_nx = re.search(r"(\d+)\s+tests?\s+run:\s+(\d+)\s+passed", txt)
if m_nx:
    total = int(m_nx.group(2))
print(total)
' 2>/dev/null || echo "unknown")"
  if [[ "$EXECUTED_COUNT" == "0" ]]; then
    G4_TEST_STATUS="DEGRADED ($TEST_RUNNER: 0 tests executed)"
    DEGRADED=1
  else
    G4_TEST_STATUS="PASS ($TEST_RUNNER, ${EXECUTED_COUNT} passed)"
  fi
fi

if [[ "$HAS_DOCTEST_TARGET" == "no" ]]; then
  G4_DOC_STATUS="N/A (no library targets)"
else
  set +e
  DOC_TEST_OUT="$(cargo test --doc ${SCOPE_ARGS[@]+"${SCOPE_ARGS[@]}"} ${FEATURE_ARGS[@]+"${FEATURE_ARGS[@]}"} ${TARGET_ARGS[@]+"${TARGET_ARGS[@]}"} 2>&1)"
  DOC_TEST_RC=$?
  set -e
  printf '%s\n' "$DOC_TEST_OUT"
  if [[ "$DOC_TEST_RC" -eq 0 ]]; then
    DOC_COUNT="$(printf '%s\n' "$DOC_TEST_OUT" | python3 -c '
import re, sys
txt = sys.stdin.read()
print(sum(int(m.group(1)) for m in re.finditer(r"test result: ok\.\s+(\d+)\s+passed", txt)))
' 2>/dev/null || echo "unknown")"
    G4_DOC_STATUS="PASS (${DOC_COUNT} passed)"
  else
    G4_DOC_STATUS="FAIL (exit $DOC_TEST_RC)"
    FAILED=1
  fi
fi

# ---------------------------------------------------------------------------
# SUMMARY RECEIPT
# ---------------------------------------------------------------------------
echo ""
echo "============================================================"
echo "  FOUR IRON GATES RECEIPT"
echo "============================================================"
printf "  Covered packages           : %s\n" "$COVERED_PKGS"
printf "  Scope / Feature / Target   : %s | %s | %s\n" \
  "${SCOPE_ARGS[*]:-<default>}" "${FEATURE_ARGS[*]:-<default>}" "${TARGET_ARGS[*]:-<host>}"
printf "  Gate 1  (Env Hygiene)      : %s\n" "$G1_STATUS"
printf "  Gate 2a (cargo fmt)        : %s\n" "$G2_FMT_STATUS"
printf "  Gate 2b (cargo clippy)     : %s\n" "$G2_CLIPPY_STATUS"
printf "  Gate 2c (lint policy)      : %s\n" "$G2_POLICY_STATUS"
printf "  Gate 3  (cargo deny)       : %s\n" "$G3_DENY_STATUS"
printf "  Gate 4a (unit/integ tests) : %s\n" "$G4_TEST_STATUS"
printf "  Gate 4b (doc-tests)        : %s\n" "$G4_DOC_STATUS"
echo "============================================================"

if [[ "$FAILED" -ne 0 ]]; then
  echo "RESULT: FAILED — Fix failing gates before claiming completion."
  exit 1
fi

if [[ "$DEGRADED" -ne 0 ]]; then
  echo "RESULT: DEGRADED — Some gates or lint policies could not run or are not active. Report explicitly!"
  if [[ "$STRICT_DEGRADED" == "1" ]]; then
    exit 3
  fi
  exit 0
fi

echo "RESULT: ALL GATES PASSED"
exit 0
