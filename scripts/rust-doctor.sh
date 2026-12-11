#!/usr/bin/env bash
set -euo pipefail

# rust-doctor.sh — Environment, RUSTC_WRAPPER conflict, and ./target hygiene check
# Inspired by ohmyrust's doctor.mjs. Exit code 2 signals a blocking wrapper conflict.

PROJECT_DIR="${1:-.}"
WARN_GB="${RUST_TARGET_WARN_GB:-5}"
ALERT_GB="${RUST_TARGET_ALERT_GB:-15}"

if [[ ! -d "$PROJECT_DIR" ]]; then
  echo "[ERROR] Directory not found: $PROJECT_DIR" >&2
  exit 1
fi

cd "$PROJECT_DIR"

echo "=== Rust Doctor: $(pwd) ==="

EXIT_CODE=0

# 1. Check Cargo manifest presence
if [[ ! -f "Cargo.toml" ]]; then
  echo "[WARN] No Cargo.toml found in $(pwd). Skipping project-local Cargo checks."
fi

# 2. Check RUSTC_WRAPPER conflicts (env vs .cargo/config.toml)
ENV_WRAPPER="${RUSTC_WRAPPER:-}"
ENV_WS_WRAPPER="${RUSTC_WORKSPACE_WRAPPER:-}"
CONFIG_WRAPPERS=""

for cfg in ".cargo/config.toml" ".cargo/config" "${CARGO_HOME:-$HOME/.cargo}/config.toml" "${CARGO_HOME:-$HOME/.cargo}/config"; do
  if [[ -f "$cfg" ]]; then
    matched="$(grep -E '^[[:space:]]*(rustc-wrapper|rustc-workspace-wrapper)[[:space:]]*=' "$cfg" || true)"
    if [[ -n "$matched" ]]; then
      CONFIG_WRAPPERS+="${cfg}: ${matched}"$'\n'
    fi
  fi
done

echo ""
echo "[1/4] RUSTC_WRAPPER Audit"
echo "  ENV RUSTC_WRAPPER           : ${ENV_WRAPPER:-<unset>}"
echo "  ENV RUSTC_WORKSPACE_WRAPPER : ${ENV_WS_WRAPPER:-<unset>}"

WRAPPER_SOURCES=0
[[ -n "$ENV_WRAPPER" ]] && WRAPPER_SOURCES=$((WRAPPER_SOURCES + 1))
[[ -n "$ENV_WS_WRAPPER" ]] && WRAPPER_SOURCES=$((WRAPPER_SOURCES + 1))

if [[ -n "$CONFIG_WRAPPERS" ]]; then
  echo "  Cargo config wrappers found :"
  while IFS= read -r line; do
    [[ -n "$line" ]] && echo "    - $line"
    [[ -n "$line" ]] && WRAPPER_SOURCES=$((WRAPPER_SOURCES + 1))
  done <<< "$CONFIG_WRAPPERS"
fi

if [[ "$WRAPPER_SOURCES" -gt 1 ]]; then
  echo "  [FAIL] Multiple RUSTC_WRAPPER layers detected ($WRAPPER_SOURCES sources)!"
  echo "         Stacked wrappers (e.g. sccache + kache + cargo-steward) cause broken/bloated builds."
  echo "         Unset duplicate env vars or consolidate into a single wrapper before building."
  EXIT_CODE=2
else
  echo "  [PASS] No stacked RUSTC_WRAPPER conflict detected."
fi

# 3. Check ./target bloat
echo ""
echo "[2/4] ./target Size Audit"
if [[ -d "target" ]]; then
  TARGET_KB="$(du -sk target | awk '{print $1}')"
  TARGET_GB="$((TARGET_KB / 1024 / 1024))"
  TARGET_HUMAN="$(du -sh target | awk '{print $1}')"
  echo "  ./target size : $TARGET_HUMAN"
  if [[ "$TARGET_GB" -ge "$ALERT_GB" ]]; then
    echo "  [WARN] ./target exceeds ${ALERT_GB}GB! Run 'cargo clean' or 'cargo sweep -t 14'."
  elif [[ "$TARGET_GB" -ge "$WARN_GB" ]]; then
    echo "  [WARN] ./target exceeds ${WARN_GB}GB. Watch feature/profile proliferation."
  else
    echo "  [PASS] ./target size is healthy (< ${WARN_GB}GB)."
  fi
else
  echo "  [PASS] No ./target directory yet."
fi

# 4. Check core & extended Rust toolchain availability
echo ""
echo "[3/4] Toolchain & Ecosystem Audit"
check_cmd() {
  local label="$1"
  local cmd="$2"
  local required="$3"
  if eval "$cmd" >/dev/null 2>&1; then
    local ver
    ver="$(eval "$cmd" 2>/dev/null | head -n 1)"
    echo "  [OK]       $label -> $ver"
  else
    if [[ "$required" == "required" ]]; then
      echo "  [MISSING]  $label (REQUIRED)"
      [[ "$EXIT_CODE" -eq 0 ]] && EXIT_CODE=1
    else
      echo "  [DEGRADED] $label (optional/gate tool not installed)"
    fi
  fi
}

check_cmd "rustc"         "command -v rustc >/dev/null && rustc --version"           "required"
check_cmd "cargo"         "command -v cargo >/dev/null && cargo --version"           "required"
check_cmd "rustfmt"       "command -v rustfmt >/dev/null && rustfmt --version"       "optional"
check_cmd "clippy"        "command -v cargo-clippy >/dev/null && cargo clippy --version" "optional"
check_cmd "cargo-deny"    "command -v cargo-deny >/dev/null && cargo-deny --version" "optional"
check_cmd "cargo-nextest" "command -v cargo-nextest >/dev/null && cargo-nextest --version" "optional"
check_cmd "miri"          "command -v rustup >/dev/null && rustup toolchain list | grep -q '^nightly' && cargo +nightly miri --version" "optional"
check_cmd "rust-anything" "command -v rust-anything >/dev/null && rust-anything --version" "optional"
check_cmd "cargo-anneal"  "command -v cargo-anneal >/dev/null && cargo-anneal --version" "optional"

# 5. Check lint guardrails presence
echo ""
echo "[4/4] Guardrail Config Audit"
if [[ -f "Cargo.toml" ]]; then
  if grep -qE '^\[(workspace\.)?lints' Cargo.toml; then
    echo "  [OK]   [lints] section found in Cargo.toml"
  else
    echo "  [WARN] No [lints] section in Cargo.toml (apply resources/Cargo.lints.toml)"
  fi
fi
[[ -f "clippy.toml" || -f ".clippy.toml" ]] && echo "  [OK]   clippy.toml present" || echo "  [WARN] clippy.toml missing (apply resources/clippy.toml)"
[[ -f "deny.toml" ]] && echo "  [OK]   deny.toml present" || echo "  [WARN] deny.toml missing (apply resources/deny.toml)"

echo ""
if [[ "$EXIT_CODE" -eq 0 ]]; then
  echo "Doctor summary: HEALTHY (exit 0)"
elif [[ "$EXIT_CODE" -eq 2 ]]; then
  echo "Doctor summary: BLOCKED BY WRAPPER CONFLICT (exit 2)"
else
  echo "Doctor summary: ISSUES FOUND (exit $EXIT_CODE)"
fi

exit "$EXIT_CODE"
