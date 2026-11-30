#!/usr/bin/env bash
# Install the Laughdots Firefox setup: FoxOne one-line theme, fx-autoconfig
# loader, the local userscripts, and the Bonjourr preset.
#
# Usage:
#   ./setup.sh                       auto-detect Firefox and the default profile
#   ./setup.sh --profile PATH        use a specific profile directory
#   ./setup.sh --firefox PATH        use a specific firefox binary or install dir
#
# The program-side files need root. The script uses sudo only when the Firefox
# install directory is not writable by the current user.

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PKG_PROGRAM="$SCRIPT_DIR/program"
PKG_PROFILE="$SCRIPT_DIR/profile"
STAMP=$(date +%Y%m%d-%H%M%S)
PROFILE_OVERRIDE=${FIREFOX_PROFILE_DIR:-}
FIREFOX_OVERRIDE=${FIREFOX_BIN:-}
PROGRAM_OVERRIDE=${FIREFOX_PROGRAM_DIR:-}

if [ -t 1 ]; then
  C_INFO=$'\033[36m'
  C_WARN=$'\033[33m'
  C_ERR=$'\033[31m'
  C_RESET=$'\033[0m'
else
  C_INFO=
  C_WARN=
  C_ERR=
  C_RESET=
fi

info() { printf '%s[firefox]%s %s\n' "$C_INFO" "$C_RESET" "$*"; }
warn() { printf '%s[firefox]%s %s\n' "$C_WARN" "$C_RESET" "$*" >&2; }
die() {
  printf '%s[firefox]%s %s\n' "$C_ERR" "$C_RESET" "$*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Install the Laughdots Firefox setup.

Options:
  --profile PATH   Firefox profile directory (the one containing prefs.js)
  --firefox PATH   firefox binary, or the Firefox install directory
  -h, --help       show this help

Environment overrides:
  FIREFOX_PROFILE_DIR   same as --profile
  FIREFOX_BIN           same as --firefox (binary)
  FIREFOX_PROGRAM_DIR   Firefox install directory (overrides detection)
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --profile)
      [ "$#" -ge 2 ] || die "--profile needs a directory"
      PROFILE_OVERRIDE=$2
      shift 2
      ;;
    --firefox)
      [ "$#" -ge 2 ] || die "--firefox needs a path"
      FIREFOX_OVERRIDE=$2
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try --help)"
      ;;
  esac
done

# ---------------------------------------------------------------------------
# Locate the Firefox install
# ---------------------------------------------------------------------------

program_dir_is_valid() {
  [ -f "$1/application.ini" ] || [ -f "$1/platform.ini" ] || [ -d "$1/defaults/pref" ]
}

find_program_dir() {
  local bin=$1
  local dir

  if [ -d "$bin" ]; then
    dir=$(cd -- "$bin" && pwd -P)
    if program_dir_is_valid "$dir"; then
      printf '%s\n' "$dir"
      return 0
    fi
    die "$dir does not look like a Firefox install directory"
  fi

  [ -e "$bin" ] || die "firefox binary not found: $bin"
  bin=$(readlink -f -- "$bin" 2>/dev/null || printf '%s' "$bin")
  dir=$(dirname -- "$bin")

  if program_dir_is_valid "$dir"; then
    printf '%s\n' "$dir"
    return 0
  fi

  # Distro wrappers often just exec the real binary from another directory.
  if [ -f "$bin" ]; then
    local target
    target=$(sed -n 's/^[[:space:]]*exec[[:space:]][[:space:]]*\([^[:space:]]*firefox[^[:space:]]*\).*/\1/p' "$bin" | tail -n 1)
    if [ -n "$target" ]; then
      [ "${target#/}" = "$target" ] && target="$dir/$target"
      target=$(readlink -f -- "$target" 2>/dev/null || printf '%s' "$target")
      if [ -f "$target" ] && program_dir_is_valid "$(dirname -- "$target")"; then
        printf '%s\n' "$(dirname -- "$target")"
        return 0
      fi
    fi
  fi

  for dir in \
    /usr/lib/firefox \
    /usr/lib64/firefox \
    /usr/lib/firefox-esr \
    /usr/lib64/firefox-esr \
    /opt/firefox \
    "$HOME/.local/share/firefox"; do
    if program_dir_is_valid "$dir"; then
      printf '%s\n' "$dir"
      return 0
    fi
  done

  die "could not find the Firefox install directory from $bin; pass --firefox PATH"
}

if [ -n "$PROGRAM_OVERRIDE" ]; then
  PROGRAM_DIR=$(find_program_dir "$PROGRAM_OVERRIDE")
else
  if [ -n "$FIREFOX_OVERRIDE" ]; then
    FIREFOX_BIN_PATH=$FIREFOX_OVERRIDE
  else
    FIREFOX_BIN_PATH=$(command -v firefox || true)
    [ -n "$FIREFOX_BIN_PATH" ] || die "firefox is not in PATH; pass --firefox PATH"
  fi
  PROGRAM_DIR=$(find_program_dir "$FIREFOX_BIN_PATH")
fi

case "$PROGRAM_DIR" in
  *'/snap/'*)
    die "Firefox is installed as a snap. Snap mounts are read-only, so the autoconfig files cannot be installed there."
    ;;
  *'/flatpak/'*)
    die "Firefox appears to be a Flatpak. Use the manual instructions for a native Firefox build, or copy the program files into the Flatpak's filesystem."
    ;;
esac

# ---------------------------------------------------------------------------
# Locate the Firefox profile
# ---------------------------------------------------------------------------

parse_profiles_ini() {
  local ini=$1
  awk -F= '
    /^\[/ {
      section = $0
      sub(/^\[/, "", section)
      sub(/\]$/, "", section)
      next
    }
    $1 == "Default" && section ~ /^Install/ { defval = $2 }
    $1 == "Path" && section ~ /^Profile/ { ppath[section] = $2 }
    $1 == "Name" && section ~ /^Profile/ { pname[section] = $2 }
    END {
      print "DEFAULT\t" defval
      for (s in ppath) print "PROFILE\t" ppath[s] "\t" pname[s]
    }
  ' "$ini"
}

find_profiles_ini() {
  local base
  for base in \
    "${XDG_CONFIG_HOME:-$HOME/.config}/mozilla/firefox" \
    "$HOME/.mozilla/firefox"; do
    if [ -f "$base/profiles.ini" ]; then
      printf '%s\n' "$base/profiles.ini"
      return 0
    fi
  done
  return 1
}

resolve_profile_path() {
  local base=$1
  local path=$2
  if [ "${path#/}" = "$path" ]; then
    printf '%s/%s\n' "$base" "$path"
  else
    printf '%s\n' "$path"
  fi
}

find_profile_dir() {
  local ini default='' kind a b
  local -a paths=() names=()
  local base resolved i

  ini=$(find_profiles_ini) || die "no profiles.ini found; pass --profile PATH"
  base=$(dirname -- "$ini")

  while IFS=$'\t' read -r kind a b; do
    case "$kind" in
      DEFAULT) default=$a ;;
      PROFILE)
        paths+=("$a")
        names+=("$b")
        ;;
    esac
  done < <(parse_profiles_ini "$ini")

  if [ -n "$default" ]; then
    for i in "${!paths[@]}"; do
      if [ "${paths[$i]}" = "$default" ] ||
         [ "$(basename -- "${paths[$i]}")" = "$default" ] ||
         [ "${names[$i]}" = "$default" ]; then
        resolved=$(resolve_profile_path "$base" "${paths[$i]}")
        printf '%s\n' "$resolved"
        return 0
      fi
    done
  fi

  if [ "${#paths[@]}" -eq 1 ]; then
    resolve_profile_path "$base" "${paths[0]}"
    return 0
  fi

  if [ "${#paths[@]}" -eq 0 ]; then
    die "profiles.ini does not list a profile; pass --profile PATH"
  fi

  if [ ! -t 0 ] || [ ! -t 1 ]; then
    die "multiple Firefox profiles found; pass --profile PATH"
  fi

  printf 'Multiple Firefox profiles found:\n' >&2
  select choice in "${paths[@]}"; do
    if [ -n "${choice:-}" ]; then
      resolve_profile_path "$base" "$choice"
      return 0
    fi
  done
}

if [ -n "$PROFILE_OVERRIDE" ]; then
  [ -d "$PROFILE_OVERRIDE" ] || die "profile directory does not exist: $PROFILE_OVERRIDE"
  PROFILE_DIR=$(cd -- "$PROFILE_OVERRIDE" && pwd -P)
else
  PROFILE_DIR=$(find_profile_dir)
  PROFILE_DIR=$(cd -- "$PROFILE_DIR" && pwd -P)
fi

if [ ! -f "$PROFILE_DIR/prefs.js" ]; then
  die "$PROFILE_DIR does not look like a Firefox profile (prefs.js is missing)"
fi

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

SUDO=()

run_root() {
  if [ "$(id -u)" -ne 0 ] && [ "${#SUDO[@]}" -eq 0 ]; then
    command -v sudo >/dev/null 2>&1 || die "root is needed to write to $PROGRAM_DIR, and sudo is not installed"
    SUDO=(sudo)
  fi
  if [ "${#SUDO[@]}" -gt 0 ]; then
    "${SUDO[@]}" "$@"
  else
    "$@"
  fi
}

install_program_file() {
  local src=$1 dst=$2
  local dir
  dir=$(dirname -- "$dst")

  if [ -e "$dst" ] && ! cmp -s -- "$src" "$dst"; then
    run_root mv -- "$dst" "$dst.bak-$STAMP"
    info "backed up $dst -> $dst.bak-$STAMP"
  fi

  if [ -w "$dir" ]; then
    install -Dm644 -- "$src" "$dst"
  else
    run_root install -Dm644 -- "$src" "$dst"
  fi
}

install_profile_file() {
  local src=$1 dst=$2
  mkdir -p -- "$(dirname -- "$dst")"

  if [ -e "$dst" ] && ! cmp -s -- "$src" "$dst"; then
    mv -- "$dst" "$dst.bak-$STAMP"
    info "backed up $dst -> $dst.bak-$STAMP"
  fi

  install -m644 -- "$src" "$dst"
}

merge_user_js() {
  local src="$PKG_PROFILE/user.js"
  local dst="$PROFILE_DIR/user.js"

  if [ ! -e "$dst" ]; then
    install -m644 -- "$src" "$dst"
    return
  fi

  if grep -Eq '^[[:space:]]*user_pref\([[:space:]]*"toolkit\.legacyUserProfileCustomizations\.stylesheets"' "$dst"; then
    info "user.js already enables profile stylesheets; leaving it unchanged"
    return
  fi

  cp -- "$dst" "$dst.bak-$STAMP"
  printf '\n\n// Added by the Laughdots Firefox setup\n' >>"$dst"
  cat -- "$src" >>"$dst"
  info "appended the stylesheet pref to $dst (backup: $dst.bak-$STAMP)"
}

# ---------------------------------------------------------------------------
# Install
# ---------------------------------------------------------------------------

info "Firefox install: $PROGRAM_DIR"
info "Firefox profile: $PROFILE_DIR"

mkdir -p -- "$PROFILE_DIR/chrome/CSS" "$PROFILE_DIR/chrome/resources"

install_program_file "$PKG_PROGRAM/config.js" "$PROGRAM_DIR/config.js"
install_program_file "$PKG_PROGRAM/defaults/pref/config-prefs.js" "$PROGRAM_DIR/defaults/pref/config-prefs.js"

install_profile_file "$PKG_PROFILE/chrome/userChrome.css" "$PROFILE_DIR/chrome/userChrome.css"
install_profile_file "$PKG_PROFILE/chrome/userContent.css" "$PROFILE_DIR/chrome/userContent.css"
install_profile_file "$PKG_PROFILE/chrome/JS/extension-panel.uc.js" "$PROFILE_DIR/chrome/JS/extension-panel.uc.js"
install_profile_file "$PKG_PROFILE/chrome/JS/foxone-scroll.uc.js" "$PROFILE_DIR/chrome/JS/foxone-scroll.uc.js"
install_profile_file "$PKG_PROFILE/chrome/JS/pinned-pill.uc.js" "$PROFILE_DIR/chrome/JS/pinned-pill.uc.js"
install_profile_file "$PKG_PROFILE/chrome/utils/boot.sys.mjs" "$PROFILE_DIR/chrome/utils/boot.sys.mjs"
install_profile_file "$PKG_PROFILE/chrome/utils/chrome.manifest" "$PROFILE_DIR/chrome/utils/chrome.manifest"
install_profile_file "$PKG_PROFILE/chrome/utils/fs.sys.mjs" "$PROFILE_DIR/chrome/utils/fs.sys.mjs"
install_profile_file "$PKG_PROFILE/chrome/utils/module_loader.mjs" "$PROFILE_DIR/chrome/utils/module_loader.mjs"
install_profile_file "$PKG_PROFILE/chrome/utils/uc_api.sys.mjs" "$PROFILE_DIR/chrome/utils/uc_api.sys.mjs"
install_profile_file "$PKG_PROFILE/chrome/utils/utils.sys.mjs" "$PROFILE_DIR/chrome/utils/utils.sys.mjs"
merge_user_js

if command -v pgrep >/dev/null 2>&1 &&
   { pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-bin >/dev/null 2>&1; }; then
  warn "Firefox is running. Quit it completely before restarting, or the chrome files will not be loaded."
fi

cat <<EOF

${C_INFO}Installed.${C_RESET}

  Program files: $PROGRAM_DIR
  Profile:       $PROFILE_DIR

Next steps:
  1. Quit Firefox completely and start it again.
  2. If the theme does not appear: open about:support, click "Clear startup cache",
     then restart Firefox.
  3. Install Bonjourr from addons.mozilla.org, then import the preset:
       $SCRIPT_DIR/bonjourr-config.json
     Bonjourr settings -> Settings management -> Import.
  4. Optional: pin Bitwarden and Multi-Account Containers in the toolbar.
     The first run moves them into the extensions panel; pinned extensions join
     the puzzle/hamburger pill automatically.

To remove the program-side autoconfig later:
  sudo rm "$PROGRAM_DIR/config.js" "$PROGRAM_DIR/defaults/pref/config-prefs.js"

EOF
