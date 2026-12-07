#!/usr/bin/env bash
# Unofficial CaptureAge (CA:DE) installer/launcher for macOS.
# CaptureAge is installed into the same Wine prefix ("bottle") that runs
# Age of Empires II: DE, so it can attach to the running game.
# Supports CrossOver, Whisky, Sikarugir/Kegworks wrappers and plain Wine
# (e.g. `brew install --cask wine-stable`). Compatible with macOS bash 3.2.
set -euo pipefail

CA_SETUP_URL="https://captureage.com/api/cade/download/prod/latest-setup"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/Library/Caches}/captureage-macos"
CONFIG_FILE="$HOME/.config/captureage-macos/env"
BIN_DIR="${CA_BIN_DIR:-$HOME/.local/bin}"
APPS_DIR="${CA_APPS_DIR:-$HOME/Applications}"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

CROSSOVER_APP="${CROSSOVER_APP:-/Applications/CrossOver.app}"
CROSSOVER_BOTTLES="$HOME/Library/Application Support/CrossOver/Bottles"
WHISKY_BOTTLES="$HOME/Library/Containers/com.isaacmarovitz.Whisky/Bottles"
WHISKY_WINE="$HOME/Library/Application Support/com.isaacmarovitz.Whisky/Libraries/Wine/bin/wine64"

# Free setup: a Sikarugir wrapper (Wine + D3DMetal) running Windows Steam.
# Engine/template pinned to the combination known to run current Steam; see
# https://github.com/mirpo/windows-steam-on-apple-silicon
SIK_ENGINE="${SIK_ENGINE:-WS12WineSikarugir10.0_6}"
SIK_TEMPLATE="${SIK_TEMPLATE:-Template-1.0.11}"
SIK_WRAPPER="${SIK_WRAPPER:-$HOME/Applications/Sikarugir/AoE2 Steam.app}"
STEAM_SETUP_URL="https://cdn.akamai.steamstatic.com/client/installer/SteamSetup.exe"

log() { printf '==> %s\n' "$*" >&2; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<EOF
Usage: $(basename "$0") <command> [options]

Commands:
  setup       Free option: download Wine (Sikarugir wrapper with D3DMetal),
              install Windows Steam into it, then open Steam so you can log in
              and install AoE2: DE (Apple Silicon, macOS 14+)
  steam       Start Steam in the detected bottle
  install     Download and install CaptureAge into the AoE2 Wine prefix,
              register captureage:// inside Wine, and create macOS helpers
  run [args]  Launch CaptureAge (extra args are passed to CaptureAge.exe)
  url <url>   Open an aoe2de:// URL with AoE2's AOEURLHelper.exe
  doctor      Show the detected Wine setup
  installed   Exit 0 if CaptureAge is installed in the detected prefix

Options for install:
  --silent    Run the CaptureAge installer without its UI (/S)
  --yes       Accept the CaptureAge terms (https://captureage.com/terms)

Environment overrides (auto-detected when unset):
  CA_WINE_FLAVOR  crossover | whisky | wrapper | wine
  WINE            Path to the wine binary
  WINEPREFIX      Wine prefix / bottle directory
  CX_BOTTLE       CrossOver bottle name
  CA_EXTRA_ARGS   Extra arguments always passed to CaptureAge.exe
EOF
}

# --- Wine detection ---------------------------------------------------------

has_aoe2() {
  [ -n "$(find_aoe2_dir "$1")" ]
}

find_aoe2_dir() {
  local prefix="$1" d
  for d in "$prefix/drive_c/Program Files (x86)/Steam/steamapps/common/AoE2DE" \
           "$prefix/drive_c/Program Files/Steam/steamapps/common/AoE2DE"; do
    if [ -d "$d" ]; then echo "$d"; return 0; fi
  done
  d="$(find "$prefix/drive_c" -maxdepth 7 -type f -name 'AoE2DE_s.exe' 2>/dev/null | head -n 1 || true)"
  [ -n "$d" ] && dirname "$d"
  return 0
}

pick_prefix() {
  # Prints the first prefix under $1 that contains AoE2DE, else the only prefix.
  local root="$1" p count=0 only=""
  [ -d "$root" ] || return 0
  for p in "$root"/*/; do
    [ -d "$p/drive_c" ] || continue
    p="${p%/}"
    if has_aoe2 "$p"; then echo "$p"; return 0; fi
    count=$((count + 1)); only="$p"
  done
  [ "$count" -eq 1 ] && echo "$only"
  return 0
}

find_plain_wine() {
  local w
  for w in wine wine64; do
    command -v "$w" >/dev/null 2>&1 && { command -v "$w"; return 0; }
  done
  for w in "/Applications/Wine Stable.app/Contents/Resources/wine/bin/wine" \
           "/Applications/Wine Staging.app/Contents/Resources/wine/bin/wine" \
           "/Applications/Wine Devel.app/Contents/Resources/wine/bin/wine"; do
    [ -x "$w" ] && { echo "$w"; return 0; }
  done
  return 0
}

detect_wine() {
  # shellcheck disable=SC1090
  [ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
  local flavor="${CA_WINE_FLAVOR:-}" prefix=""

  if [ -z "$flavor" ] || [ "$flavor" = crossover ]; then
    if [ -x "$CROSSOVER_APP/Contents/SharedSupport/CrossOver/bin/wine" ]; then
      if [ -n "${CX_BOTTLE:-}" ]; then prefix="$CROSSOVER_BOTTLES/$CX_BOTTLE"
      else prefix="${WINEPREFIX:-$(pick_prefix "$CROSSOVER_BOTTLES")}"; fi
      if [ -n "$prefix" ] && { [ "$flavor" = crossover ] || has_aoe2 "$prefix"; }; then
        CA_WINE_FLAVOR=crossover
        WINE="${WINE:-$CROSSOVER_APP/Contents/SharedSupport/CrossOver/bin/wine}"
        WINEPREFIX="$prefix"; CX_BOTTLE="$(basename "$prefix")"
      fi
    fi
  fi

  if [ -z "${CA_WINE_FLAVOR:-}" ] && { [ -z "$flavor" ] || [ "$flavor" = whisky ]; }; then
    if [ -x "$WHISKY_WINE" ]; then
      prefix="${WINEPREFIX:-$(pick_prefix "$WHISKY_BOTTLES")}"
      if [ -n "$prefix" ] && { [ "$flavor" = whisky ] || has_aoe2 "$prefix"; }; then
        CA_WINE_FLAVOR=whisky; WINE="${WINE:-$WHISKY_WINE}"; WINEPREFIX="$prefix"
      fi
    fi
  fi

  if [ -z "${CA_WINE_FLAVOR:-}" ] && { [ -z "$flavor" ] || [ "$flavor" = wrapper ]; }; then
    # Sikarugir / Kegworks / Wineskin style wrappers
    local app pfx
    for app in "$HOME/Applications/Sikarugir"/*.app "$HOME/Applications/Kegworks"/*.app "$HOME/Applications"/*.app "/Applications"/*.app; do
      for pfx in "$app/Contents" "$app/Contents/SharedSupport/prefix"; do
        [ -d "$pfx/drive_c" ] || continue
        if has_aoe2 "$pfx" || [ "${WINEPREFIX:-}" = "$pfx" ]; then
          CA_WINE_FLAVOR=wrapper; WINEPREFIX="$pfx"; CA_WRAPPER="$app"
          if [ -z "${WINE:-}" ]; then
            WINE="$app/Contents/SharedSupport/wine/bin/wine"
            [ -x "$WINE" ] || WINE="$app/Contents/SharedSupport/wine/bin/wine64"
          fi
          break 2
        fi
      done
    done
  fi

  if [ -z "${CA_WINE_FLAVOR:-}" ]; then
    WINE="${WINE:-$(find_plain_wine)}"
    [ -n "$WINE" ] || die "no Wine found. Install CrossOver, Whisky, or 'brew install --cask --no-quarantine wine-stable', then install Steam + AoE2 in it."
    CA_WINE_FLAVOR=wine; WINEPREFIX="${WINEPREFIX:-$HOME/.wine}"
  fi

  [ -d "$WINEPREFIX/drive_c" ] || die "Wine prefix not found: $WINEPREFIX (set WINEPREFIX or CX_BOTTLE)"
  if [ "$CA_WINE_FLAVOR" = wrapper ]; then
    [ -n "${CA_WRAPPER:-}" ] || CA_WRAPPER="$(wrapper_of "$WINEPREFIX")"
    wrapper_env
  fi
  export WINE WINEPREFIX CA_WINE_FLAVOR
  [ -n "${CX_BOTTLE:-}" ] && export CX_BOTTLE
  AOE2_DIR="$(find_aoe2_dir "$WINEPREFIX")"
  return 0
}

wrapper_of() {
  case "$1" in
    */Contents/SharedSupport/prefix) echo "${1%/Contents/SharedSupport/prefix}" ;;
    */Contents) echo "${1%/Contents}" ;;
  esac
}

# Match the wrapper's sync settings: every process sharing a wineserver must agree.
wrapper_env() {
  local plist="${CA_WRAPPER:-}/Contents/Info.plist" k v
  [ -f "$plist" ] || return 0
  for k in WINEMSYNC WINEESYNC; do
    v="$(/usr/libexec/PlistBuddy -c "Print :$k" "$plist" 2>/dev/null || true)"
    case "$v" in 1|true) export "$k=1" ;; 0|false) unset "$k" ;; esac
  done
  return 0
}

wine_run() {
  if [ "$CA_WINE_FLAVOR" = crossover ]; then
    "$WINE" --bottle "$CX_BOTTLE" "$@"
  else
    "$WINE" "$@"
  fi
}

reg_add() { wine_run reg add "$@" >/dev/null; }

# Prints the unix path of the installed CaptureAge directory (CADE or legacy CaptureAge).
find_ca_dir() {
  local d
  for d in "$WINEPREFIX"/drive_c/users/*/AppData/Local/Programs/CADE \
           "$WINEPREFIX"/drive_c/users/*/AppData/Local/Programs/CaptureAge; do
    [ -f "$d/CaptureAge.exe" ] && { echo "$d"; return 0; }
  done
  return 0
}

# Converts a path inside drive_c to a Windows path (C:\...).
to_win_path() {
  local rel="${1#"$WINEPREFIX"/drive_c/}"
  printf 'C:\\%s' "${rel//\//\\}"
}

save_config() {
  mkdir -p "$(dirname "$CONFIG_FILE")"
  {
    echo "CA_WINE_FLAVOR='$CA_WINE_FLAVOR'"
    echo "WINE='$WINE'"
    echo "WINEPREFIX='$WINEPREFIX'"
    [ -n "${CX_BOTTLE:-}" ] && echo "CX_BOTTLE='$CX_BOTTLE'"
    [ -n "${CA_WRAPPER:-}" ] && echo "CA_WRAPPER='$CA_WRAPPER'"
  } > "$CONFIG_FILE"
  return 0
}

# --- macOS helper apps -----------------------------------------------------

make_applet() {
  # make_applet <App Name> <AppleScript source> [url-scheme]
  local name="$1" src="$2" scheme="${3:-}" app="$APPS_DIR/$1.app" plist
  mkdir -p "$APPS_DIR"
  rm -rf "$app"
  printf '%s\n' "$src" | osacompile -o "$app" -
  plist="$app/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.captureage-macos.$(echo "$name" | tr -cd '[:alnum:]')" "$plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.captureage-macos.$(echo "$name" | tr -cd '[:alnum:]')" "$plist"
  if [ -n "$scheme" ]; then
    /usr/libexec/PlistBuddy \
      -c "Add :CFBundleURLTypes array" \
      -c "Add :CFBundleURLTypes:0 dict" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLName string $name" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string $scheme" \
      "$plist"
  fi
  codesign --force --deep --sign - "$app" >/dev/null 2>&1 || true
  if [ -x "$LSREGISTER" ]; then "$LSREGISTER" -f "$app" || true; fi
  log "Created $app"
}

install_helpers() {
  local self="$BIN_DIR/captureage-macos"
  if [ -n "${CA_FROM_APP:-}" ]; then
    log "Done. Open 'CaptureAge for Mac' again (with AoE2 running) to start CaptureAge."
    return 0
  fi
  mkdir -p "$BIN_DIR"
  if [ "$(cd "$(dirname "$0")" && pwd)/$(basename "$0")" != "$self" ]; then
    cp "$0" "$self"; chmod +x "$self"
  fi
  printf '#!/usr/bin/env bash\nexec "%s" run "$@"\n' "$self" > "$BIN_DIR/captureage"
  printf '#!/usr/bin/env bash\nexec "%s" url "$@"\n' "$self" > "$BIN_DIR/aoe2url"
  chmod +x "$BIN_DIR/captureage" "$BIN_DIR/aoe2url"
  log "Installed $BIN_DIR/captureage and $BIN_DIR/aoe2url"

  if [ -n "${CA_FROM_APP:-}" ]; then return 0; fi
  command -v osacompile >/dev/null 2>&1 || { log "osacompile missing; skipping .app helpers"; return 0; }
  make_applet "CaptureAge" "do shell script quoted form of \"$self\" & \" run > /dev/null 2>&1 &\""
  make_applet "AoE2 URL Helper" "on open location theURL
	do shell script quoted form of \"$self\" & \" url \" & quoted form of theURL & \" > /dev/null 2>&1 &\"
end open location
on run
	display dialog \"Opens aoe2de:// links in Age of Empires II (Wine).\" buttons {\"OK\"} default button 1
end run" aoe2de
}

# --- commands --------------------------------------------------------------

cmd_doctor() {
  detect_wine
  echo "flavor:     $CA_WINE_FLAVOR"
  echo "wine:       $WINE"
  echo "prefix:     $WINEPREFIX"
  [ -n "${CX_BOTTLE:-}" ] && echo "bottle:     $CX_BOTTLE"
  echo "aoe2:       ${AOE2_DIR:-NOT FOUND}"
  echo "captureage: $(find_ca_dir || true)"
  wine_run --version 2>/dev/null || true
}

fetch() {
  # fetch <url> <dest>: download unless already present
  if [ -s "$2" ]; then log "Using cached $(basename "$2")"; return 0; fi
  log "Downloading $(basename "$2")"
  curl -fL --progress-bar -o "$2.part" "$1" && mv "$2.part" "$2"
}

cmd_setup() {
  [ "$(uname -s)" = Darwin ] || die "setup only works on macOS"
  [ "$(uname -m)" = arm64 ] || die "the free setup needs an Apple Silicon Mac. On Intel Macs use CrossOver or 'brew install --cask --no-quarantine wine-stable'."
  local major; major="$(sw_vers -productVersion | cut -d. -f1)"
  [ "$major" -ge 14 ] || die "macOS 14 (Sonoma) or later required"

  local launch="$SIK_WRAPPER/Contents/MacOS/Sikarugir"
  local plist="$SIK_WRAPPER/Contents/Info.plist"
  local steam_exe="$SIK_WRAPPER/Contents/drive_c/Program Files (x86)/Steam/steam.exe"
  local dl="$CACHE_DIR/sikarugir"

  echo "Free setup: Wine (Sikarugir wrapper with D3DMetal) + Windows Steam."
  echo "Needs about 15 GB of disk for Wine, Steam and AoE2. Nothing is changed outside:"
  echo "  $SIK_WRAPPER"
  echo "  $CACHE_DIR"
  echo

  if ! /usr/bin/pgrep -q oahd; then
    log "Installing Rosetta 2 (Wine runs Intel code; may ask for your password)"
    /usr/sbin/softwareupdate --install-rosetta --agree-to-license
  fi

  if [ -d "$SIK_WRAPPER" ]; then
    log "Wrapper already exists: $SIK_WRAPPER"
  else
    mkdir -p "$dl" "$(dirname "$SIK_WRAPPER")"
    fetch "https://github.com/Sikarugir-App/Wrapper/releases/download/v1.0/$SIK_TEMPLATE.tar.xz" "$dl/$SIK_TEMPLATE.tar.xz"
    fetch "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/$SIK_ENGINE.tar.xz" "$dl/$SIK_ENGINE.tar.xz"
    log "Assembling $SIK_WRAPPER"
    local tmp; tmp="$(mktemp -d)"
    tar -xf "$dl/$SIK_TEMPLATE.tar.xz" -C "$tmp"
    mv "$tmp/$SIK_TEMPLATE.app" "$SIK_WRAPPER.part"
    tar -xf "$dl/$SIK_ENGINE.tar.xz" -C "$SIK_WRAPPER.part/Contents/SharedSupport"
    mv "$SIK_WRAPPER.part/Contents/SharedSupport/wswine.bundle" "$SIK_WRAPPER.part/Contents/SharedSupport/wine"
    xattr -dr com.apple.quarantine "$SIK_WRAPPER.part" 2>/dev/null || true
    mv "$SIK_WRAPPER.part" "$SIK_WRAPPER"
    rm -rf "$tmp"
  fi

  # D3DMetal on (fastest backend for AoE2 on Apple Silicon); start Steam by default.
  plutil -replace D3DMETAL -integer 1 "$plist"
  plutil -replace DXVK -integer 0 "$plist"
  plutil -replace DXMT -integer 0 "$plist"
  plutil -replace WINEMSYNC -integer 1 "$plist"
  plutil -replace "Program Name and Path" -string "/Program Files (x86)/Steam/steam.exe" "$plist"
  plutil -replace "Skip Gecko" -integer 1 "$plist"
  plutil -replace "Skip Mono" -integer 1 "$plist"

  if [ ! -d "$SIK_WRAPPER/Contents/drive_c/windows/system32" ]; then
    log "Creating the Windows environment (a window may flash; takes a minute)"
    "$launch" WSS-wineprefixcreate
  fi
  [ -d "$SIK_WRAPPER/Contents/drive_c/Program Files (x86)" ] || die "Wine prefix creation failed in $SIK_WRAPPER"

  if [ ! -f "$steam_exe" ]; then
    mkdir -p "$CACHE_DIR"
    fetch "$STEAM_SETUP_URL" "$CACHE_DIR/SteamSetup.exe"
    echo
    echo ">>> The Steam installer opens next. Keep the default folder"
    echo ">>> (C:\\Program Files (x86)\\Steam) and UNTICK 'Run Steam' at the end."
    echo ">>> If asked about Mono or Gecko, click Cancel."
    echo
    "$launch" WSS-installer "$CACHE_DIR/SteamSetup.exe"
    [ -f "$steam_exe" ] || die "steam.exe not found. Re-run setup and keep the default install folder."
  fi

  CA_WINE_FLAVOR=wrapper; CA_WRAPPER="$SIK_WRAPPER"; WINEPREFIX="$SIK_WRAPPER/Contents"
  WINE="$SIK_WRAPPER/Contents/SharedSupport/wine/bin/wine"
  [ -x "$WINE" ] || WINE="$SIK_WRAPPER/Contents/SharedSupport/wine/bin/wine64"
  save_config

  log "Starting Steam. The first start downloads updates and can look frozen for a few minutes."
  cat <<EOF

Next:
  1. Log in to Steam and install Age of Empires II: Definitive Edition.
  2. In Steam > Settings > Interface, turn off "GPU accelerated rendering in web views"
     if the Steam window is blank or crashes.
  3. Start AoE2 once, then open CaptureAge for Mac again to install CaptureAge.
     (Command line: $(basename "$0") install)

Steam later: open "$SIK_WRAPPER"
EOF
  open "$SIK_WRAPPER"
}

cmd_steam() {
  detect_wine
  if [ "$CA_WINE_FLAVOR" = wrapper ] && [ -n "${CA_WRAPPER:-}" ]; then
    open "$CA_WRAPPER"; return 0
  fi
  local exe
  for exe in "$WINEPREFIX/drive_c/Program Files (x86)/Steam/steam.exe" "$WINEPREFIX/drive_c/Program Files/Steam/steam.exe"; do
    if [ -f "$exe" ]; then
      wine_run "$(to_win_path "$exe")" >/dev/null 2>&1 &
      return 0
    fi
  done
  die "Steam not found in $WINEPREFIX"
}

cmd_install() {
  local silent=0 yes=0 arg
  for arg in "$@"; do
    case "$arg" in
      --silent) silent=1 ;;
      --yes|-y) yes=1 ;;
      *) die "unknown option: $arg" ;;
    esac
  done

  echo "UNOFFICIAL CaptureAge installer for macOS. Provided AS IS."
  if [ "$yes" -ne 1 ]; then
    printf 'Do you accept the CaptureAge terms and conditions (https://captureage.com/terms)? [y/N] '
    read -r reply
    case "$reply" in y|Y|yes|YES) ;; *) echo "Terms not accepted, exiting."; exit 0 ;; esac
  fi

  detect_wine
  log "Using $CA_WINE_FLAVOR wine: $WINE"
  log "Prefix: $WINEPREFIX"
  if [ -z "$AOE2_DIR" ]; then
    log "WARNING: AoE2DE not found in this prefix. CaptureAge must be installed in the same prefix/bottle as the game."
  fi
  save_config

  mkdir -p "$CACHE_DIR"
  log "Downloading CaptureAge installer"
  curl -fsSL "$CA_SETUP_URL" -o "$CACHE_DIR/CaptureAgeSetup.exe"

  log "Setting Windows version to Windows 10"
  reg_add 'HKCU\Software\Wine' /v Version /d win10 /f
  # Prefer the d3dcompiler_47.dll that ships with CaptureAge over Wine's builtin.
  reg_add 'HKCU\Software\Wine\DllOverrides' /v d3dcompiler_47 /d native,builtin /f

  log "Running CaptureAge installer"
  echo "Note: CaptureAge may show errors until AoE2 has been started once; launch a replay with"
  echo "\"Spectate with CA\" in-game, then CaptureAge should start normally."
  if [ "$silent" -eq 1 ]; then
    wine_run "$CACHE_DIR/CaptureAgeSetup.exe" /S || true
  else
    wine_run "$CACHE_DIR/CaptureAgeSetup.exe" || true
  fi

  local ca_dir ca_win
  ca_dir="$(find_ca_dir)"
  [ -n "$ca_dir" ] || die "CaptureAge.exe not found after install in $WINEPREFIX/drive_c/users/*/AppData/Local/Programs"
  ca_win="$(to_win_path "$ca_dir")"
  log "CaptureAge installed at $ca_win"

  # Registry entries so "Spectate with CA" in AoE2 opens CaptureAge.
  # Based on https://gist.github.com/TeknoHamster/d8b2f90a1cd618074aa1e35c81e7bc4b
  log "Registering captureage:// inside Wine"
  local root
  for root in 'HKCU\Software\Classes' 'HKLM\Software\Classes'; do
    reg_add "$root\\captureage" /ve /d "URL:captureage" /f
    reg_add "$root\\captureage" /v "URL Protocol" /d "" /f
    reg_add "$root\\captureage\\shell\\open\\command" /ve /d "\"$ca_win\\CaptureAge.exe\" \"%1\"" /f
  done
  for root in HKCU HKLM; do
    reg_add "$root\\Software\\Microsoft\\Windows\\CurrentVersion\\App Paths\\CaptureAge.exe" /ve /d "$ca_win\\CaptureAge.exe" /f
    reg_add "$root\\Software\\Microsoft\\Windows\\CurrentVersion\\App Paths\\CaptureAge.exe" /v Path /d "$ca_win" /f
  done

  install_helpers
  [ -n "${CA_FROM_APP:-}" ] || log "Done. Start AoE2, then run 'captureage' (or open ~/Applications/CaptureAge.app)."
}

cmd_run() {
  detect_wine
  local ca_dir
  ca_dir="$(find_ca_dir)"
  [ -n "$ca_dir" ] || die "CaptureAge is not installed in $WINEPREFIX. Run: $(basename "$0") install"
  cd "$ca_dir"
  local exe; exe="$(to_win_path "$ca_dir")\\CaptureAge.exe"
  # Chromium's separate GPU process can't draw into the window under Wine, so the GPU
  # work has to stay in-process. CaptureAge relaunches itself without the flag after a
  # self-update; the watchdog below restarts it with the flag.
  # shellcheck disable=SC2086
  wine_run "$exe" --in-process-gpu ${CA_EXTRA_ARGS:-} "$@" &
  [ "${CA_WATCH:-1}" = 1 ] || { wait; return; }
  local end=$(( $(date +%s) + ${CA_WATCH_SECS:-900} )) relaunches=0 seen=0 pids
  while [ "$(date +%s)" -lt "$end" ]; do
    sleep 3
    pids="$(ca_unflagged_pids)"
    if [ -z "$pids" ]; then seen=0; continue; fi
    seen=$((seen + 1))
    [ "$seen" -ge 2 ] || continue
    [ "$relaunches" -lt 3 ] || break
    log "CaptureAge restarted itself without --in-process-gpu (update?); relaunching"
    # shellcheck disable=SC2086
    kill $pids 2>/dev/null || true
    sleep 3
    # shellcheck disable=SC2086
    wine_run "$exe" --in-process-gpu ${CA_EXTRA_ARGS:-} &
    relaunches=$((relaunches + 1)); seen=0
    end=$(( $(date +%s) + ${CA_WATCH_SECS:-900} ))
  done
}

# PIDs of CaptureAge main processes started without --in-process-gpu.
# Wine shows Windows processes with their Windows path as argv[0].
ca_unflagged_pids() {
  ps -axo pid=,command= | awk '
    /[\\\/](CaptureAge|CADE)[\\\/]CaptureAge\.exe/ && !/--type=/ && !/--in-process-gpu/ && !/captureage-macos/ { print $1 }'
}

cmd_url() {
  detect_wine
  [ -n "$AOE2_DIR" ] || die "AoE2DE not found in $WINEPREFIX"
  local helper="$AOE2_DIR/Tools_Builds/AOEURLHelper.exe"
  [ -f "$helper" ] || die "AOEURLHelper.exe not found: $helper"
  exec_wine "$(to_win_path "$helper")" "$@"
}

exec_wine() {
  if [ "$CA_WINE_FLAVOR" = crossover ]; then
    exec "$WINE" --bottle "$CX_BOTTLE" "$@"
  else
    exec "$WINE" "$@"
  fi
}

main() {
  local cmd="${1:-}"
  [ $# -gt 0 ] && shift
  case "$cmd" in
    setup) cmd_setup ;;
    steam) cmd_steam ;;
    install) cmd_install "$@" ;;
    run) cmd_run "$@" ;;
    url) cmd_url "$@" ;;
    doctor) cmd_doctor ;;
    installed) detect_wine; [ -n "$(find_ca_dir)" ] ;;
    -h|--help|help|"") usage ;;
    *) usage; exit 1 ;;
  esac
}

main "$@"
