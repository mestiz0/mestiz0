#!/bin/bash
# Trading Journal.app: what runs when the app is double-clicked.
#
# - Not running yet: starts the journal in the background and opens it in the browser.
#   The first start installs its Python packages, which takes a few minutes.
# - Already running: asks whether to open it, show the data folder, or stop it.
#
# Your trades, settings and logs live in ~/Library/Application Support/Trading Journal AI,
# never inside the app, so replacing the app with a newer one keeps them.
#
# macOS runs this with its own bash 3.2: no bash 4 features here.

set -u

APP_TITLE="Trading Journal"
PORT="${TRADING_JOURNAL_PORT:-8017}"
URL="http://127.0.0.1:$PORT"

CONTENTS="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$CONTENTS/Resources/app"
SUPPORT="$HOME/Library/Application Support/Trading Journal AI"
VENV="$SUPPORT/python"
LOG_DIR="$SUPPORT/logs"
LOG="$LOG_DIR/journal.log"
PIDFILE="$SUPPORT/journal.pid"

mkdir -p "$SUPPORT" "$LOG_DIR"

# ── Small helpers ─────────────────────────────────────────────────────────────

# AppleScript string literal: escape backslashes and quotes.
as_quote() {
  local s="${1//\\/\\\\}"
  printf '"%s"' "${s//\"/\\\"}"
}

# alert MESSAGE BUTTON... ; prints the button pressed (the last one is the default).
alert() {
  local msg="$1"; shift
  local buttons="" b
  for b in "$@"; do
    [ -n "$buttons" ] && buttons="$buttons, "
    buttons="$buttons$(as_quote "$b")"
  done
  local last; for last in "$@"; do :; done
  osascript -e "button returned of (display dialog $(as_quote "$msg") with title $(as_quote "$APP_TITLE") buttons {$buttons} default button $(as_quote "$last") with icon note)" 2>/dev/null
}

notify() {
  osascript -e "display notification $(as_quote "$1") with title $(as_quote "$APP_TITLE")" >/dev/null 2>&1 || true
}

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >>"$LOG"; }

show_log_and_exit() {
  local choice
  choice="$(alert "$1

Details are in the log file." "Close" "Show Log")"
  [ "$choice" = "Show Log" ] && open -R "$LOG"
  exit 1
}

# 0 when this journal answers on the port; 1 when nothing does; 2 when something else does.
journal_status() {
  local body
  body="$(curl -s --max-time 2 "$URL/api/health" 2>/dev/null)" || return 1
  case "$body" in
    *trading-journal-ai*) return 0 ;;
  esac
  curl -s --max-time 2 -o /dev/null "$URL/" 2>/dev/null && return 2
  return 1
}

stop_journal() {
  local pid=""
  [ -f "$PIDFILE" ] && pid="$(cat "$PIDFILE" 2>/dev/null)"
  if [ -n "$pid" ] && kill "$pid" 2>/dev/null; then
    local i=0
    while kill -0 "$pid" 2>/dev/null && [ $i -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
    kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$PIDFILE"
  log "Stopped."
}

# ── Refuse to run from a temporary copy ───────────────────────────────────────

# An app opened straight from Downloads (or a zip) runs from a read-only, randomly named copy
# that macOS deletes later. Ask for it to be moved to Applications first.
case "$CONTENTS" in
  */AppTranslocation/*)
    alert "Please move Trading Journal to your Applications folder, then open it from there.

In Finder: drag Trading Journal from Downloads onto Applications in the sidebar." "OK" >/dev/null
    exit 0
    ;;
esac

# ── Already running? ──────────────────────────────────────────────────────────

journal_status; status=$?
if [ $status -eq 0 ]; then
  choice="$(alert "Trading Journal is running." "Stop Journal" "Show Data Folder" "Open Journal")"
  case "$choice" in
    "Open Journal") open "$URL" ;;
    "Show Data Folder") open "$SUPPORT" ;;
    "Stop Journal") stop_journal; notify "Trading Journal stopped." ;;
  esac
  exit 0
elif [ $status -eq 2 ]; then
  alert "Another program is already using port $PORT, so Trading Journal cannot start.

Quit that program and open Trading Journal again." "OK" >/dev/null
  exit 1
fi

# ── Find Python 3.11 or newer ─────────────────────────────────────────────────

# Apps opened from Finder do not get your Terminal PATH, so look where the installers put it.
# /usr/bin/python3 is left out: it is 3.9 at best, and without the developer tools it pops up an
# install prompt instead of running.
find_python() {
  local c
  for c in \
    /Library/Frameworks/Python.framework/Versions/3.13/bin/python3 \
    /Library/Frameworks/Python.framework/Versions/3.12/bin/python3 \
    /Library/Frameworks/Python.framework/Versions/3.14/bin/python3 \
    /Library/Frameworks/Python.framework/Versions/3.11/bin/python3 \
    /opt/homebrew/bin/python3.13 /opt/homebrew/bin/python3.12 \
    /opt/homebrew/bin/python3.14 /opt/homebrew/bin/python3.11 /opt/homebrew/bin/python3 \
    /usr/local/bin/python3.13 /usr/local/bin/python3.12 \
    /usr/local/bin/python3.14 /usr/local/bin/python3.11 /usr/local/bin/python3 \
    "$HOME/.pyenv/shims/python3"; do
    if [ -x "$c" ] && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null; then
      echo "$c"
      return 0
    fi
  done
  return 1
}

# ── Install or update the Python packages ─────────────────────────────────────

REQS="$APP_DIR/backend/requirements.txt"
STAMP="$VENV/.installed"

ensure_packages() {
  local want
  want="$(cat "$REQS" "$APP_DIR/VERSION" 2>/dev/null | shasum -a 256 | cut -d' ' -f1)"
  if [ -f "$STAMP" ] && [ "$(cat "$STAMP")" = "$want" ] \
     && "$VENV/bin/python" -c 'import sys' 2>/dev/null; then
    return 0
  fi

  local py
  if [ ! -x "$VENV/bin/python" ] || ! "$VENV/bin/python" -c 'import sys' 2>/dev/null; then
    py="$(find_python)" || {
      local choice
      choice="$(alert "Trading Journal needs Python 3.11 or newer, which is not installed yet.

1. Click Download Python and install the macOS version from python.org.
2. Open Trading Journal again." "Cancel" "Download Python")"
      [ "$choice" = "Download Python" ] && open "https://www.python.org/downloads/macos/"
      exit 1
    }
    log "Creating the Python environment with $py"
    rm -rf "$VENV"
    "$py" -m venv "$VENV" >>"$LOG" 2>&1 || show_log_and_exit "Could not set up Python for Trading Journal."
  fi

  notify "Setting up for the first time. This takes a few minutes; the journal opens when it is ready."
  log "Installing Python packages"
  "$VENV/bin/python" -m pip install --disable-pip-version-check --quiet --upgrade pip >>"$LOG" 2>&1
  "$VENV/bin/python" -m pip install --disable-pip-version-check --quiet -r "$REQS" >>"$LOG" 2>&1 \
    || show_log_and_exit "Could not install the packages Trading Journal needs. Check your internet connection and open it again."
  echo "$want" >"$STAMP"
  log "Packages installed."
}

ensure_packages

# ── Settings file for your optional API keys ──────────────────────────────────

if [ ! -f "$SUPPORT/settings.env" ]; then
  cp "$APP_DIR/.env.example" "$SUPPORT/settings.env" 2>/dev/null || touch "$SUPPORT/settings.env"
fi

# ── Start ─────────────────────────────────────────────────────────────────────

export DATABASE_PATH="$SUPPORT/trading_journal.db"
export UPLOAD_DIR="$SUPPORT/uploads"
export UPDATE_CHECK_CACHE="$SUPPORT/update_check.json"
export JOURNAL_ENV_FILE="$SUPPORT/settings.env"
export FRONTEND_BUILD_DIR="$APP_DIR/frontend"

log "Starting on $URL"
cd "$APP_DIR/backend" || show_log_and_exit "The app is incomplete. Download it again."
nohup "$VENV/bin/python" -m uvicorn main:app --host 127.0.0.1 --port "$PORT" >>"$LOG" 2>&1 </dev/null &
echo $! >"$PIDFILE"

i=0
while [ $i -lt 120 ]; do
  if journal_status; then
    open "$URL"
    exit 0
  fi
  if ! kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
    rm -f "$PIDFILE"
    show_log_and_exit "Trading Journal stopped while starting."
  fi
  sleep 0.5
  i=$((i + 1))
done
show_log_and_exit "Trading Journal took too long to start."
