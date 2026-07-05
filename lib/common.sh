#!/usr/bin/env bash
# lib/common.sh — logging, prompts, root/TTY handling shared by every script.
# Sourced, never executed. Requires bash 4+. No side effects on source.
#
# Design note: customer-facing output NEVER names the telephony engine
# (FreeSWITCH). It is "the telephony services" everywhere (docs/product/06 §3).

# --- colours (disabled when not a TTY or NO_COLOR is set) --------------------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_BLUE=$'\033[34m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""
fi

# --- logging -----------------------------------------------------------------
log()   { printf '%s\n' "${C_DIM}[$(date +%H:%M:%S)]${C_RESET} $*"; }
info()  { printf '%s\n' "${C_BLUE}${C_BOLD}==>${C_RESET} $*"; }
ok()    { printf '%s\n' "${C_GREEN}${C_BOLD} ✔${C_RESET} $*"; }
warn()  { printf '%s\n' "${C_YELLOW}${C_BOLD} !${C_RESET} $*" >&2; }
err()   { printf '%s\n' "${C_RED}${C_BOLD} x${C_RESET} $*" >&2; }
die()   { err "$*"; exit 1; }

# --- privilege / environment -------------------------------------------------
require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    die "This step needs root. Re-run with sudo:  sudo $0 $*"
  fi
}

is_tty() { [[ -t 0 && -t 1 ]]; }

# NONINTERACTIVE=1 (or piped stdin) suppresses all prompts and takes defaults
# / flag values — the same script serves interactive installs and automation.
noninteractive() { [[ "${NONINTERACTIVE:-0}" == "1" ]] || ! is_tty; }

# --- prompts (every prompt has a flag/default for automation) ----------------
# ask "Question" "default"   -> echoes the answer
ask() {
  local prompt="$1" default="${2:-}"
  if noninteractive; then printf '%s' "$default"; return 0; fi
  local reply
  read -r -p "${prompt}${default:+ [$default]}: " reply
  printf '%s' "${reply:-$default}"
}

# confirm "Question" "Y|N default"  -> returns 0 for yes
confirm() {
  local prompt="$1" default="${2:-Y}"
  if noninteractive; then [[ "${default^^}" == "Y" ]]; return; fi
  local reply
  read -r -p "${prompt} $([[ ${default^^} == Y ]] && echo '[Y/n]' || echo '[y/N]'): " reply
  reply="${reply:-$default}"
  [[ "${reply,,}" == y* ]]
}

# --- misc helpers ------------------------------------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

# run "description" cmd args...   — echoes intent, aborts install on failure
run() {
  local desc="$1"; shift
  log "${desc}"
  if ! "$@"; then die "Failed: ${desc}"; fi
}

rand_hex() { head -c "${1:-32}" /dev/urandom | od -An -tx1 | tr -d ' \n'; }

# Resolve this repo's root regardless of which script sourced us.
installer_root() {
  local src="${BASH_SOURCE[0]}"
  cd "$(dirname "$src")/.." >/dev/null 2>&1 && pwd
}

INSTALLER_VERSION="0.9.0"
DATA_DIR="/var/lib/linuxpbx"
INSTALL_DIR="/opt/linuxpbx"
BACKUP_DIR="/var/backups/linuxpbx"
