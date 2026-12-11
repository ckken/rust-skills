#!/usr/bin/env bash
set -euo pipefail

# rust-doctor.sh — Environment, Cargo wrapper precedence, target cache,
# toolchain, and strict-lint policy diagnostic.
# Portable across macOS Bash 3.2 and GNU Linux Bash.
#
# Exit codes:
#   0 = Healthy (or only optional tools/configs DEGRADED)
#   1 = Blocking error (invalid args, missing rustc/cargo, metadata failure)
#   2 = Blocking wrapper conflict (highest priority; never masked by exit 1)

PROJECT_DIR="${1:-.}"
WARN_GB_RAW="${RUST_TARGET_WARN_GB:-5}"
ALERT_GB_RAW="${RUST_TARGET_ALERT_GB:-15}"

if [[ ! -d "$PROJECT_DIR" ]]; then
  echo "[ERROR] Directory not found: $PROJECT_DIR" >&2
  exit 1
fi

is_uint() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

if ! is_uint "$WARN_GB_RAW" || ! is_uint "$ALERT_GB_RAW"; then
  echo "[ERROR] RUST_TARGET_WARN_GB ('$WARN_GB_RAW') and RUST_TARGET_ALERT_GB ('$ALERT_GB_RAW') must be non-negative integers." >&2
  exit 1
fi

WARN_GB="$((10#$WARN_GB_RAW))"
ALERT_GB="$((10#$ALERT_GB_RAW))"
if [[ "$WARN_GB" -gt "$ALERT_GB" ]]; then
  echo "[ERROR] RUST_TARGET_WARN_GB ($WARN_GB) cannot exceed RUST_TARGET_ALERT_GB ($ALERT_GB)." >&2
  exit 1
fi

cd "$PROJECT_DIR"
ABS_PROJECT_DIR="$(pwd)"

echo "=== Rust Doctor: $ABS_PROJECT_DIR ==="

HAS_WRAPPER_CONFLICT=0
HAS_CORE_ERROR=0

HAS_CARGO_TOML=0
if [[ -f "Cargo.toml" ]]; then
  HAS_CARGO_TOML=1
else
  echo "[WARN] No Cargo.toml found in $ABS_PROJECT_DIR. Skipping project-local Cargo checks."
fi

# ---------------------------------------------------------------------------
# [1/4] Cargo RUSTC_WRAPPER & RUSTC_WORKSPACE_WRAPPER Precedence Audit
# ---------------------------------------------------------------------------
echo ""
echo "[1/4] RUSTC_WRAPPER Precedence Audit"

# Helper: find config value walking project dir -> / -> $CARGO_HOME (Cargo order: closest wins)
find_cargo_config_key() {
  local key="$1"
  local dir="$ABS_PROJECT_DIR"
  local cfg=""
  local val=""

  while true; do
    for cfg in "$dir/.cargo/config.toml" "$dir/.cargo/config"; do
      if [[ -f "$cfg" ]]; then
        val="$(python3 - "$cfg" "$key" <<'PY' 2>/dev/null || true
import re, sys
path, key = sys.argv[1], sys.argv[2]
text = open(path, "r", encoding="utf-8", errors="replace").read()
in_build = False
for raw in text.splitlines():
    line = raw.split("#", 1)[0].strip()
    if not line:
        continue
    if line.startswith("["):
        sec = line.strip("[] ").strip()
        in_build = (sec == "build")
        continue
    if in_build:
        m = re.match(rf'^{re.escape(key)}\s*=\s*"([^"]*)"', line)
        if m:
            print(f"{path}::{m.group(1)}")
            sys.exit(0)
PY
)"
        if [[ -n "$val" ]]; then
          printf '%s' "$val"
          return 0
        fi
      fi
    done
    if [[ "$dir" == "/" ]]; then
      break
    fi
    dir="$(dirname "$dir")"
  done

  local cargo_home="${CARGO_HOME:-$HOME/.cargo}"
  for cfg in "$cargo_home/config.toml" "$cargo_home/config"; do
    if [[ -f "$cfg" ]]; then
      val="$(python3 - "$cfg" "$key" <<'PY' 2>/dev/null || true
import re, sys
path, key = sys.argv[1], sys.argv[2]
text = open(path, "r", encoding="utf-8", errors="replace").read()
in_build = False
for raw in text.splitlines():
    line = raw.split("#", 1)[0].strip()
    if not line:
        continue
    if line.startswith("["):
        sec = line.strip("[] ").strip()
        in_build = (sec == "build")
        continue
    if in_build:
        m = re.match(rf'^{re.escape(key)}\s*=\s*"([^"]*)"', line)
        if m:
            print(f"{path}::{m.group(1)}")
            sys.exit(0)
PY
)"
      if [[ -n "$val" ]]; then
        printf '%s' "$val"
        return 0
      fi
    fi
  done
  return 0
}

# Resolve effective rustc-wrapper (Cargo precedence: RUSTC_WRAPPER > CARGO_BUILD_RUSTC_WRAPPER > config)
EFF_WRAPPER=""
EFF_WRAPPER_SRC="unset"
if [[ -n "${RUSTC_WRAPPER+x}" ]]; then
  EFF_WRAPPER="$RUSTC_WRAPPER"
  EFF_WRAPPER_SRC="env:RUSTC_WRAPPER"
elif [[ -n "${CARGO_BUILD_RUSTC_WRAPPER+x}" ]]; then
  EFF_WRAPPER="$CARGO_BUILD_RUSTC_WRAPPER"
  EFF_WRAPPER_SRC="env:CARGO_BUILD_RUSTC_WRAPPER"
else
  cfg_hit="$(find_cargo_config_key "rustc-wrapper")"
  if [[ -n "$cfg_hit" ]]; then
    EFF_WRAPPER_SRC="config:${cfg_hit%%::*}"
    EFF_WRAPPER="${cfg_hit#*::}"
  fi
fi

# Resolve effective rustc-workspace-wrapper
EFF_WS_WRAPPER=""
EFF_WS_WRAPPER_SRC="unset"
if [[ -n "${RUSTC_WORKSPACE_WRAPPER+x}" ]]; then
  EFF_WS_WRAPPER="$RUSTC_WORKSPACE_WRAPPER"
  EFF_WS_WRAPPER_SRC="env:RUSTC_WORKSPACE_WRAPPER"
elif [[ -n "${CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER+x}" ]]; then
  EFF_WS_WRAPPER="$CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER"
  EFF_WS_WRAPPER_SRC="env:CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER"
else
  cfg_ws_hit="$(find_cargo_config_key "rustc-workspace-wrapper")"
  if [[ -n "$cfg_ws_hit" ]]; then
    EFF_WS_WRAPPER_SRC="config:${cfg_ws_hit%%::*}"
    EFF_WS_WRAPPER="${cfg_ws_hit#*::}"
  fi
fi

fmt_val() {
  local v="$1"
  local src="$2"
  if [[ "$src" == "unset" ]]; then
    printf '<unset>'
  elif [[ -z "$v" ]]; then
    printf '<explicitly empty> (%s)' "$src"
  else
    printf '%s (%s)' "$v" "$src"
  fi
}

echo "  Effective rustc-wrapper           : $(fmt_val "$EFF_WRAPPER" "$EFF_WRAPPER_SRC")"
echo "  Effective rustc-workspace-wrapper : $(fmt_val "$EFF_WS_WRAPPER" "$EFF_WS_WRAPPER_SRC")"

# Check whether env and config specify DIFFERENT non-empty wrappers on the same key (informational override notice)
cfg_w_raw="$(find_cargo_config_key "rustc-wrapper")"
if [[ "$EFF_WRAPPER_SRC" == env:* && -n "$cfg_w_raw" ]]; then
  cfg_w_val="${cfg_w_raw#*::}"
  if [[ -n "$EFF_WRAPPER" && -n "$cfg_w_val" && "$EFF_WRAPPER" != "$cfg_w_val" ]]; then
    echo "  [INFO] Env '$EFF_WRAPPER' overrides config rustc-wrapper '$cfg_w_val' (${cfg_w_raw%%::*}); Cargo applies only the env value."
  elif [[ -n "$EFF_WRAPPER" && "$EFF_WRAPPER" == "$cfg_w_val" ]]; then
    echo "  [INFO] Same rustc-wrapper '$EFF_WRAPPER' defined in both env and config (harmless override, not stacked)."
  fi
fi

# True stacking conflict: BOTH effective wrapper layers are active and non-empty
# (Cargo executes: <rustc-wrapper> <rustc-workspace-wrapper> rustc ...).
if [[ -n "$EFF_WRAPPER" && -n "$EFF_WS_WRAPPER" ]]; then
  if [[ "${RUST_ALLOW_NESTED_WRAPPERS:-0}" == "1" ]]; then
    echo "  [WARN] Nested wrappers active ('$EFF_WRAPPER' -> '$EFF_WS_WRAPPER'), allowed via RUST_ALLOW_NESTED_WRAPPERS=1."
  else
    echo "  [FAIL] Stacked Cargo wrapper layers detected!"
    echo "         Cargo will invoke: $EFF_WRAPPER $EFF_WS_WRAPPER rustc ..."
    echo "         Consolidate to a single wrapper or set RUST_ALLOW_NESTED_WRAPPERS=1 if intentionally nested."
    HAS_WRAPPER_CONFLICT=1
  fi
else
  echo "  [PASS] No stacked RUSTC_WRAPPER conflict detected."
fi

# ---------------------------------------------------------------------------
# [2/4] Target Directory Size Audit (honors cargo metadata & CARGO_TARGET_DIR)
# ---------------------------------------------------------------------------
echo ""
echo "[2/4] Target Directory Size Audit"

TARGET_DIR=""
WS_ROOT="$ABS_PROJECT_DIR"
METADATA_JSON=""

if [[ "$HAS_CARGO_TOML" -eq 1 && "$HAS_WRAPPER_CONFLICT" -eq 0 ]] && command -v cargo >/dev/null 2>&1; then
  if METADATA_JSON="$(cargo metadata --no-deps --format-version 1 2>/dev/null)"; then
    if command -v python3 >/dev/null 2>&1; then
      TARGET_DIR="$(printf '%s' "$METADATA_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("target_directory",""))' 2>/dev/null || true)"
      WS_ROOT="$(printf '%s' "$METADATA_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("workspace_root",""))' 2>/dev/null || printf '%s' "$ABS_PROJECT_DIR")"
    fi
  else
    echo "  [WARN] 'cargo metadata --no-deps' failed; falling back to CARGO_TARGET_DIR / ./target."
  fi
fi

if [[ -z "$TARGET_DIR" ]]; then
  if [[ -n "${CARGO_TARGET_DIR:-}" ]]; then
    TARGET_DIR="$CARGO_TARGET_DIR"
  else
    TARGET_DIR="$ABS_PROJECT_DIR/target"
  fi
fi

echo "  Resolved target_directory : $TARGET_DIR"
if [[ -d "$TARGET_DIR" ]]; then
  # Trailing "/." dereferences symlinks identically on macOS BSD du and GNU du
  if DU_OUT="$(du -sk "$TARGET_DIR/." 2>/dev/null)"; then
    TARGET_KB="${DU_OUT%%[[:space:]]*}"
    if is_uint "$TARGET_KB"; then
      TARGET_GB="$((TARGET_KB / 1024 / 1024))"
      TARGET_HUMAN="$(awk -v kb="$TARGET_KB" 'BEGIN {
        if (kb >= 1048576) printf "%.2f GB", kb / 1048576;
        else if (kb >= 1024) printf "%.1f MB", kb / 1024;
        else printf "%d KB", kb;
      }')"
      echo "  Target cache size         : $TARGET_HUMAN"
      if [[ "$TARGET_GB" -ge "$ALERT_GB" ]]; then
        echo "  [WARN] Target dir exceeds ${ALERT_GB}GB! Consider 'cargo clean' or 'cargo sweep -t 14'."
      elif [[ "$TARGET_GB" -ge "$WARN_GB" ]]; then
        echo "  [WARN] Target dir exceeds ${WARN_GB}GB. Watch feature/profile proliferation."
      else
        echo "  [PASS] Target dir size is healthy (< ${WARN_GB}GB)."
      fi
    else
      echo "  [WARN] Could not parse du output for $TARGET_DIR."
    fi
  else
    echo "  [WARN] Failed to measure size of $TARGET_DIR."
  fi
else
  echo "  [PASS] Target directory does not exist yet."
fi

# ---------------------------------------------------------------------------
# [3/4] Toolchain & Ecosystem Audit (no eval, single execution, no SIGPIPE)
# ---------------------------------------------------------------------------
echo ""
echo "[3/4] Toolchain & Ecosystem Audit"

probe_tool() {
  local label="$1"
  local required="$2"
  local bin="$3"
  shift 3

  if ! command -v "$bin" >/dev/null 2>&1; then
    if [[ "$required" == "required" ]]; then
      echo "  [MISSING]  $label (REQUIRED)"
      HAS_CORE_ERROR=1
    else
      echo "  [DEGRADED] $label (not installed)"
    fi
    return 0
  fi

  local out=""
  if out="$("$bin" "$@" 2>/dev/null)"; then
    local first_line="${out%%$'\n'*}"
    echo "  [OK]       $label -> $first_line"
  else
    if [[ "$required" == "required" ]]; then
      echo "  [MISSING]  $label (command failed)"
      HAS_CORE_ERROR=1
    else
      echo "  [DEGRADED] $label (installed binary failed to report version)"
    fi
  fi
}

probe_tool "rustc"         "required" "rustc"         --version
probe_tool "cargo"         "required" "cargo"         --version
probe_tool "rustfmt"       "optional" "rustfmt"       --version
probe_tool "clippy"        "optional" "cargo-clippy"  --version
probe_tool "cargo-deny"    "optional" "cargo-deny"    --version
probe_tool "cargo-nextest" "optional" "cargo-nextest" --version
probe_tool "ohmyrust"      "optional" "ohmyrust"      --version
probe_tool "rust-anything" "optional" "rust-anything" --version
probe_tool "cargo-anneal"  "optional" "cargo-anneal"  --version

# Miri requires nightly toolchain; check toolchain list without invoking cargo +nightly blindly
if command -v rustup >/dev/null 2>&1; then
  tc_list="$(rustup toolchain list 2>/dev/null || true)"
  case "$tc_list" in
    *nightly*)
      if miri_out="$(cargo +nightly miri --version 2>/dev/null)"; then
        echo "  [OK]       miri -> ${miri_out%%$'\n'*}"
      else
        echo "  [DEGRADED] miri (nightly installed, but miri component missing)"
      fi
      ;;
    *)
      echo "  [DEGRADED] miri (nightly toolchain not installed)"
      ;;
  esac
else
  echo "  [DEGRADED] miri (rustup not found)"
fi

# ---------------------------------------------------------------------------
# [4/4] Guardrail & Effective Lint Policy Audit
# ---------------------------------------------------------------------------
echo ""
echo "[4/4] Guardrail & Effective Lint Policy Audit"

if [[ -f "$WS_ROOT/clippy.toml" || -f "$WS_ROOT/.clippy.toml" || -f "clippy.toml" || -f ".clippy.toml" ]]; then
  echo "  [OK]       clippy.toml present"
else
  echo "  [DEGRADED] clippy.toml missing (see resources/clippy.toml)"
fi

if [[ -f "$WS_ROOT/deny.toml" || -f "deny.toml" ]]; then
  echo "  [OK]       deny.toml present"
else
  echo "  [DEGRADED] deny.toml missing (see resources/deny.toml)"
fi

if [[ -n "$METADATA_JSON" ]] && command -v python3 >/dev/null 2>&1; then
  printf '%s' "$METADATA_JSON" | python3 -c '
import json, pathlib, re, sys

ws_root = pathlib.Path(sys.argv[1])
meta = json.loads(sys.stdin.read())
ws_members = set(meta.get("workspace_members", []))
pkgs = [p for p in meta.get("packages", []) if p.get("id") in ws_members]

root_manifest = ws_root / "Cargo.toml"
root_text = root_manifest.read_text(encoding="utf-8", errors="replace") if root_manifest.exists() else ""

required_clippy = ["unwrap_used", "expect_used", "await_holding_lock", "undocumented_unsafe_blocks"]
ws_clippy_section = ""
m = re.search(r"(?ms)^\[workspace\.lints\.clippy\]\s*(.*?)(?=^\[|\Z)", root_text)
if m:
    ws_clippy_section = m.group(1)

def active_lints(text, inherits_ws):
    found = set()
    sec = ""
    m_pkg = re.search(r"(?ms)^\[lints\.clippy\]\s*(.*?)(?=^\[|\Z)", text)
    if m_pkg:
        sec += "\n" + m_pkg.group(1)
    if inherits_ws:
        sec += "\n" + ws_clippy_section
    for key in required_clippy:
        if re.search(r"(?m)^\s*" + re.escape(key) + r"\s*=\s*(\"deny\"|\"forbid\"|\{[^}]*level\s*=\s*\"(deny|forbid)\")", sec):
            found.add(key)
    if re.search(r"(?m)^\s*(fn_params_excessive_bools|pedantic)\s*=\s*(\"warn\"|\"deny\"|\"forbid\"|\{[^}]*level\s*=\s*\"(warn|deny|forbid)\")", sec):
        found.add("fn_params_excessive_bools")
    return found

clippy_toml = ws_root / "clippy.toml"
if not clippy_toml.exists():
    clippy_toml = ws_root / ".clippy.toml"
has_bool_limit = clippy_toml.exists() and bool(re.search(r"(?m)^\s*max-fn-params-bools\s*=\s*0\b", clippy_toml.read_text(encoding="utf-8", errors="replace")))

all_ok = True
for p in pkgs:
    mpath = pathlib.Path(p["manifest_path"])
    ptext = mpath.read_text(encoding="utf-8", errors="replace") if mpath.exists() else ""
    inherits = bool(re.search(r"(?m)^\s*lints\.workspace\s*=\s*true\b", ptext) or re.search(r"(?ms)^\[lints\]\s*[^\[]*workspace\s*=\s*true\b", ptext))
    active = active_lints(ptext, inherits)
    missing = [k for k in required_clippy if k not in active]
    if has_bool_limit and "fn_params_excessive_bools" not in active:
        missing.append("fn_params_excessive_bools(not enabled in [lints.clippy])")
    name = p["name"]
    if missing:
        all_ok = False
        print("  [DEGRADED] Package \x27%s\x27: missing strict lints -> %s" % (name, ", ".join(missing)))
    else:
        print("  [OK]       Package \x27%s\x27: strict lint policy active" % (name,))

if not pkgs:
    print("  [WARN]     No workspace member packages detected.")
elif all_ok:
    print("  [OK]       All workspace members enforce required strict lints.")
' "$WS_ROOT"
elif [[ "$HAS_CARGO_TOML" -eq 1 ]]; then
  echo "  [DEGRADED] Could not inspect per-member lint inheritance (needs cargo metadata + python3)."
fi

# ---------------------------------------------------------------------------
# Summary & Deterministic Exit Code (2 > 1 > 0)
# ---------------------------------------------------------------------------
echo ""
if [[ "$HAS_WRAPPER_CONFLICT" -ne 0 ]]; then
  echo "Doctor summary: BLOCKED BY WRAPPER CONFLICT (exit 2)"
  exit 2
elif [[ "$HAS_CORE_ERROR" -ne 0 ]]; then
  echo "Doctor summary: CORE TOOLCHAIN ISSUES FOUND (exit 1)"
  exit 1
else
  echo "Doctor summary: HEALTHY (exit 0)"
  exit 0
fi
