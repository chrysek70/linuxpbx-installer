#!/usr/bin/env bash
#
# install-cloud-common.sh — shared logic for every cloud variant. Cloud
# installs are ~95% native (docs/product/06 §3): they source the same libs
# and add provider-specific detection (metadata service, the public IP SIP
# must advertise, and provider-firewall guidance). Sourced by install-<cloud>.sh.
#
set -euo pipefail
CLOUD_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${CLOUD_SELF_DIR}/lib/common.sh"
# shellcheck source=lib/detect.sh
. "${CLOUD_SELF_DIR}/lib/detect.sh"

# curl a cloud metadata endpoint with a short timeout; empty on failure.
meta() { curl -fsS --max-time 3 ${2:+-H "$2"} "$1" 2>/dev/null || true; }

cloud_run_native() {
  local provider="$1" public_ip="$2" fw_hint="$3"
  require_root
  detect_all
  info "Cloud provider: ${provider}"
  if [[ -n "${public_ip}" ]]; then
    export DETECT_PUBLIC_IP="${public_ip}"
    export PBX_ADVERTISE_IP="${public_ip}"
    ok "SIP will advertise the provider public IP: ${public_ip}"
  fi
  [[ -n "${fw_hint}" ]] && warn "Firewall: ${fw_hint}"
  exec "${CLOUD_SELF_DIR}/install-native.sh"
}
