#!/usr/bin/env bash
# lib/preflight.sh — the minimum-requirements gate (docs/product/06 §3).
# Warn below recommended; refuse below the hard floor. Sourced after detect.

# shellcheck source=lib/common.sh
[[ -n "${C_RESET+x}" ]] || { echo "source lib/common.sh first" >&2; return 1 2>/dev/null || exit 1; }

# Recommended: 2 vCPU / 2 GB / 20 GB. Hard floor: 1 GB RAM, 10 GB disk.
PREFLIGHT_MIN_MEM_MB=1024
PREFLIGHT_REC_MEM_MB=2048
PREFLIGHT_MIN_DISK_GB=10
PREFLIGHT_REC_DISK_GB=20

preflight() {
  local fatal=0

  if [[ "${DETECT_ARCH}" != "amd64" && "${DETECT_ARCH}" != "arm64" ]]; then
    err "Unsupported architecture: ${DETECT_ARCH}. Supported: amd64, arm64."
    fatal=1
  fi

  if ! detect_supported; then
    warn "Unsupported OS: ${DETECT_OS} ${DETECT_OS_VERSION}. Officially supported: Ubuntu 24.04/26.04, Rocky/Alma/RHEL 9+."
    warn "Docker Compose install works on any host with Docker Engine + Compose v2."
    if ! confirm "Continue anyway (community-supported)?" "N"; then fatal=1; fi
  fi

  if (( DETECT_MEM_MB < PREFLIGHT_MIN_MEM_MB )); then
    err "Only ${DETECT_MEM_MB} MB RAM — the hard minimum is ${PREFLIGHT_MIN_MEM_MB} MB. Refusing to install."
    fatal=1
  elif (( DETECT_MEM_MB < PREFLIGHT_REC_MEM_MB )); then
    warn "Only ${DETECT_MEM_MB} MB RAM (recommended ${PREFLIGHT_REC_MEM_MB} MB). Small deployments only."
  fi

  if (( DETECT_DISK_GB < PREFLIGHT_MIN_DISK_GB )); then
    err "Only ${DETECT_DISK_GB} GB free on / — the hard minimum is ${PREFLIGHT_MIN_DISK_GB} GB. Refusing to install."
    fatal=1
  elif (( DETECT_DISK_GB < PREFLIGHT_REC_DISK_GB )); then
    warn "Only ${DETECT_DISK_GB} GB free (recommended ${PREFLIGHT_REC_DISK_GB} GB)."
  fi

  if [[ "${DETECT_CONTAINER}" == "yes" && "${1:-}" != "docker" ]]; then
    warn "Running inside a container. Native install is not designed for this; prefer the Docker Compose method."
  fi

  (( fatal == 0 )) || die "Preflight failed. Fix the issues above and re-run."
  ok "Preflight passed."
}
