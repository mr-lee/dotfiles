#!/usr/bin/env bash
# One-click setup for the Antigravity CLI (`agy`) two-line status line.
#
# One-liner (no clone needed):
#   curl -fsSL https://raw.githubusercontent.com/mr-lee/dotfiles/master/setup-agy-statusline.sh | bash
#
# Local checkout:
#   ./setup-agy-statusline.sh [--dry-run] [--symlink] [--target DIR] [--uninstall]
set -euo pipefail

TARGET_DIR="${HOME}"
REPO_RAW_URL="${AGY_STATUSLINE_RAW_URL:-https://raw.githubusercontent.com/mr-lee/dotfiles/master}"
SYMLINK=false
UNINSTALL=false
DRY_RUN=false

SOURCE_PATH="${BASH_SOURCE[0]:-}"
SCRIPT_DIR=""
if [[ -n "$SOURCE_PATH" && -f "$SOURCE_PATH" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "$SOURCE_PATH")" && pwd)"
fi

usage() {
  cat <<'EOF'
Usage: setup-agy-statusline.sh [options]

Installs the two-line Antigravity CLI (`agy`) status line to ~/.local/bin/agy-statusline
and enables it in ~/.gemini/antigravity-cli/settings.json.

Works both from a local dotfiles checkout and directly via curl | bash:
  curl -fsSL https://raw.githubusercontent.com/mr-lee/dotfiles/master/setup-agy-statusline.sh | bash

Options:
  --target DIR        Install into DIR instead of $HOME
  --symlink           Symlink ~/.local/bin/agy-statusline to the local repo file
  --uninstall         Remove ~/.local/bin/agy-statusline and unset statusLine in settings.json
  --dry-run           Show what would be done without making changes
  -h, --help          Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      [[ $# -ge 2 ]] || { echo "ERROR: --target requires a directory" >&2; exit 2; }
      TARGET_DIR="$2"
      shift 2
      ;;
    --symlink)
      SYMLINK=true
      shift
      ;;
    --uninstall)
      UNINSTALL=true
      shift
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "ERROR: python3 is required to install and run agy-statusline." >&2
  exit 1
fi

LOCAL_BIN="${TARGET_DIR}/.local/bin"
INSTALL_PATH="${LOCAL_BIN}/agy-statusline"
SETTINGS_DIR="${TARGET_DIR}/.gemini/antigravity-cli"
SETTINGS_FILE="${SETTINGS_DIR}/settings.json"
STATUSLINE_CMD="python3 ${INSTALL_PATH}"

LOCAL_SRC=""
if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/agy-statusline" ]]; then
  LOCAL_SRC="${SCRIPT_DIR}/agy-statusline"
fi

download_script() {
  local dest="$1"
  local url="${REPO_RAW_URL%/}/agy-statusline"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$dest"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url"
  else
    echo "ERROR: curl or wget is required to download agy-statusline." >&2
    exit 1
  fi
}

uninstall_statusline() {
  echo "Antigravity status line uninstall -> ${TARGET_DIR}"
  if [[ "$DRY_RUN" == true ]]; then
    echo "(dry run - no changes will be made)"
  fi

  if [[ -L "$INSTALL_PATH" || -e "$INSTALL_PATH" ]]; then
    echo "  remove  ${INSTALL_PATH}"
    if [[ "$DRY_RUN" == false ]]; then
      rm -f "$INSTALL_PATH"
    fi
  else
    echo "  ok  ${INSTALL_PATH} not present"
  fi

  if [[ -f "$SETTINGS_FILE" ]]; then
    python3 - "$SETTINGS_FILE" "$STATUSLINE_CMD" "$DRY_RUN" <<'PY'
import json
import os
import stat
import sys
import tempfile

settings_path, expected_cmd, dry_run_str = sys.argv[1:4]
dry_run = dry_run_str == "true"

with open(settings_path, "r", encoding="utf-8") as fh:
    data = json.load(fh)
if not isinstance(data, dict):
    print(f"  WARN  {settings_path} is not a JSON object; skipping")
    sys.exit(0)

sl = data.get("statusLine")
if not isinstance(sl, dict) or sl.get("command") != expected_cmd:
    print(f"  ok  {settings_path} does not reference {expected_cmd}")
    sys.exit(0)

print(f"  update  removing statusLine from {settings_path}")
if dry_run:
    sys.exit(0)

del data["statusLine"]
mode = stat.S_IMODE(os.stat(settings_path).st_mode)
parent = os.path.dirname(settings_path)
fd, tmp_path = tempfile.mkstemp(prefix=".settings.", dir=parent)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as out:
        json.dump(data, out, indent=2)
        out.write("\n")
    os.chmod(tmp_path, mode)
    os.replace(tmp_path, settings_path)
except Exception:
    try:
        os.unlink(tmp_path)
    except OSError:
        pass
    raise
PY
  else
    echo "  ok  ${SETTINGS_FILE} not present"
  fi

  echo "Done."
}

if [[ "$UNINSTALL" == true ]]; then
  uninstall_statusline
  exit 0
fi

echo "Antigravity status line setup -> ${TARGET_DIR}"
if [[ "$DRY_RUN" == true ]]; then
  echo "(dry run - no changes will be made)"
fi

# 1. Install agy-statusline into ~/.local/bin/agy-statusline
if [[ -n "$LOCAL_SRC" ]]; then
  if [[ "$SYMLINK" == true ]]; then
    if [[ -L "$INSTALL_PATH" && "$(readlink "$INSTALL_PATH")" == "$LOCAL_SRC" ]]; then
      echo "  ok  ${INSTALL_PATH} (already linked)"
    else
      echo "  link  ${INSTALL_PATH} -> ${LOCAL_SRC}"
      if [[ "$DRY_RUN" == false ]]; then
        mkdir -p "$LOCAL_BIN"
        ln -sf "$LOCAL_SRC" "$INSTALL_PATH"
      fi
    fi
  else
    echo "  install  ${INSTALL_PATH} (from local checkout)"
    if [[ "$DRY_RUN" == false ]]; then
      mkdir -p "$LOCAL_BIN"
      if [[ -L "$INSTALL_PATH" ]]; then
        rm -f "$INSTALL_PATH"
      fi
      install -m 755 "$LOCAL_SRC" "$INSTALL_PATH"
    fi
  fi
else
  if [[ "$SYMLINK" == true ]]; then
    echo "  WARN  --symlink ignored when running without a local checkout; installing copy" >&2
  fi
  echo "  download  ${REPO_RAW_URL%/}/agy-statusline -> ${INSTALL_PATH}"
  if [[ "$DRY_RUN" == false ]]; then
    mkdir -p "$LOCAL_BIN"
    tmp_script="$(mktemp "${LOCAL_BIN}/.agy-statusline.XXXXXX")"
    trap 'rm -f "${tmp_script:-}"' EXIT
    download_script "$tmp_script"
    if ! head -n 1 "$tmp_script" | grep -q '^#!/usr/bin/env python3'; then
      echo "ERROR: downloaded file does not look like a Python 3 script." >&2
      exit 1
    fi
    python3 -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$tmp_script"
    chmod 755 "$tmp_script"
    mv "$tmp_script" "$INSTALL_PATH"
    trap - EXIT
  fi
fi

# 2. Wire up ~/.gemini/antigravity-cli/settings.json
python3 - "$SETTINGS_FILE" "$STATUSLINE_CMD" "$DRY_RUN" <<'PY'
import json
import os
import shutil
import stat
import sys
import tempfile

settings_path, cmd, dry_run_str = sys.argv[1:4]
dry_run = dry_run_str == "true"

desired = {
    "type": "command",
    "command": cmd,
    "enabled": True,
}

if os.path.exists(settings_path):
    try:
        with open(settings_path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    except ValueError as exc:
        sys.stderr.write(f"ERROR: {settings_path} is not valid JSON ({exc}); refusing to overwrite.\n")
        sys.exit(1)
    if not isinstance(data, dict):
        sys.stderr.write(f"ERROR: {settings_path} must contain a JSON object; refusing to overwrite.\n")
        sys.exit(1)

    existing = data.get("statusLine")
    if existing == desired:
        print(f"  ok  {settings_path} (already configured)")
        sys.exit(0)

    backup_path = settings_path + ".bak"
    if existing is not None and not os.path.exists(backup_path):
        print(f"  backup  {settings_path} -> {backup_path}")
        if not dry_run:
            shutil.copy2(settings_path, backup_path)

    print(f"  update  {settings_path}")
    if dry_run:
        sys.exit(0)

    data["statusLine"] = desired
    mode = stat.S_IMODE(os.stat(settings_path).st_mode)
else:
    print(f"  create  {settings_path}")
    if dry_run:
        sys.exit(0)
    os.makedirs(os.path.dirname(settings_path), exist_ok=True)
    data = {"statusLine": desired}
    mode = 0o600

parent = os.path.dirname(settings_path)
fd, tmp_path = tempfile.mkstemp(prefix=".settings.", dir=parent)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as out:
        json.dump(data, out, indent=2)
        out.write("\n")
    os.chmod(tmp_path, mode)
    os.replace(tmp_path, settings_path)
except Exception:
    try:
        os.unlink(tmp_path)
    except OSError:
        pass
    raise
PY

# 3. Smoke test
if [[ "$DRY_RUN" == false ]]; then
  preview="$(printf '%s' '{"model":{"display_name":"Gemini 2.5 Pro","effort":"high"},"version":"1.5.0","cycle_mode":"auto","agent_state":"idle","context_window":{"context_window_size":256000,"current_usage":{"input_tokens":42000,"cache_read_input_tokens":84000},"total_input_tokens":126000,"total_output_tokens":4800},"workspace":{"current_dir":"~/project"},"vcs":{"branch":"main","dirty":false},"conversation_id":"preview-12345678","terminal_width":100}' | python3 "$INSTALL_PATH")"
  echo ""
  echo "Preview:"
  printf '%s\n' "$preview"
fi

echo ""
echo "Done. Restart agy (or run /statusline inside agy) to activate."
