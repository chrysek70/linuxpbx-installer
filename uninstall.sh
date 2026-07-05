#!/usr/bin/env bash
# uninstall.sh — stop and remove LinuxPBX. Data is PRESERVED unless --purge
# (docs/product/06 §3): a phone system's data must never vanish by accident.
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
# shellcheck source=lib/detect.sh
. "${SELF_DIR}/lib/detect.sh"
require_root
detect_all

PURGE=0
[[ "${1:-}" == "--purge" ]] && PURGE=1

info "Stopping services"
if [[ -f /opt/linuxpbx-docker/docker-compose.yml ]]; then
  ( cd /opt/linuxpbx-docker && docker compose down )
else
  systemctl disable --now linuxpbx linuxpbxd linuxpbx-engine 2>/dev/null || true
  case "${DETECT_PKG}" in
    apt) apt-get remove -y -qq linuxpbx linuxpbx-agent linuxpbx-engine-freeswitch 2>/dev/null || true ;;
    dnf) dnf remove -y -q linuxpbx linuxpbx-agent linuxpbx-engine-freeswitch 2>/dev/null || true ;;
  esac
fi

if (( PURGE )); then
  warn "PURGE: deleting all data (${DATA_DIR}, ${BACKUP_DIR}, ${INSTALL_DIR})."
  if confirm "This DELETES your PBX config, recordings, and backups. Are you absolutely sure?" "N"; then
    rm -rf "${DATA_DIR}" "${BACKUP_DIR}" "${INSTALL_DIR}" /opt/linuxpbx-docker
    ok "Purged."
  else
    warn "Purge cancelled — data left in place."
  fi
else
  ok "LinuxPBX removed. Data preserved in ${DATA_DIR} and ${BACKUP_DIR}."
  echo "   Re-install and it will pick up where it left off; add --purge to delete data."
fi
