#!/usr/bin/env bash
# restore.sh — rebuild a PBX from a backup archive. This is BOTH the restore
# path and the migration path (move to new hardware / OS): install fresh, then
# restore (docs/product/06 §3).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
require_root

ARCHIVE="${1:-}"
[[ -n "${ARCHIVE}" && -f "${ARCHIVE}" ]] || die "usage: restore.sh <backup-archive>"

# If nothing is installed yet, lay down the app first, then restore into it.
if ! have linuxpbx-ctl; then
  info "No LinuxPBX here yet — installing the base system first (Community), then restoring."
  NONINTERACTIVE=1 "${SELF_DIR}/install-native.sh"
fi

info "Restoring from ${ARCHIVE}"
warn "This overwrites the current database and configuration with the archive's contents."
if ! confirm "Continue?" "N"; then die "Aborted."; fi
exec linuxpbx-ctl restore "${ARCHIVE}" --force
