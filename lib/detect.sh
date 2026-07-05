#!/usr/bin/env bash
# lib/detect.sh — gather everything install decisions depend on
# (docs/product/06-INSTALLER-ARCHITECTURE §5). Sourced. Populates DETECT_*
# globals and prints a summary with detect_summary.

# shellcheck source=lib/common.sh
[[ -n "${C_RESET+x}" ]] || { echo "source lib/common.sh first" >&2; return 1 2>/dev/null || exit 1; }

detect_os() {
  DETECT_OS="unknown"; DETECT_OS_VERSION=""; DETECT_OS_ID=""; DETECT_PKG=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    DETECT_OS="${NAME:-unknown}"
    DETECT_OS_VERSION="${VERSION_ID:-}"
    DETECT_OS_ID="${ID:-}"
  fi
  case "${DETECT_OS_ID}" in
    ubuntu|debian) DETECT_PKG="apt" ;;
    rocky|almalinux|rhel|centos|fedora) DETECT_PKG="dnf" ;;
    *) DETECT_PKG="" ;;
  esac
}

detect_arch() {
  DETECT_ARCH="$(uname -m)"
  case "${DETECT_ARCH}" in
    x86_64|amd64) DETECT_ARCH="amd64" ;;
    aarch64|arm64) DETECT_ARCH="arm64" ;;
  esac
}

detect_resources() {
  DETECT_CPU="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 1)"
  if [[ -r /proc/meminfo ]]; then
    DETECT_MEM_MB="$(( $(awk '/MemTotal/{print $2}' /proc/meminfo) / 1024 ))"
  else
    DETECT_MEM_MB="$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1048576 ))"
  fi
  DETECT_DISK_GB="$(df -Pk / 2>/dev/null | awk 'NR==2{printf "%d", $4/1048576}')"
}

detect_virt() {
  DETECT_VIRT="none"
  if have systemd-detect-virt; then
    DETECT_VIRT="$(systemd-detect-virt 2>/dev/null || echo none)"
  fi
  DETECT_CONTAINER="no"
  [[ -f /.dockerenv || "${DETECT_VIRT}" == "docker" || "${DETECT_VIRT}" == "lxc" ]] && DETECT_CONTAINER="yes"
}

detect_docker() {
  DETECT_DOCKER="no"; DETECT_COMPOSE="no"
  if have docker; then
    DETECT_DOCKER="yes"
    if docker compose version >/dev/null 2>&1; then DETECT_COMPOSE="yes"; fi
  fi
}

detect_firewall() {
  DETECT_FIREWALL="none"
  if have firewall-cmd; then DETECT_FIREWALL="firewalld"
  elif have ufw; then DETECT_FIREWALL="ufw"
  elif have nft; then DETECT_FIREWALL="nftables"
  elif have iptables; then DETECT_FIREWALL="iptables"; fi
}

# The #1 support ticket, preempted: something already on 80/443/5060.
detect_port_conflicts() {
  DETECT_PORT_CONFLICTS=""
  local port
  for port in 80 443 5060 5061; do
    if have ss && ss -ltn "( sport = :${port} )" 2>/dev/null | grep -q ":${port}"; then
      DETECT_PORT_CONFLICTS+="${port} "
    fi
  done
  DETECT_PORT_CONFLICTS="${DETECT_PORT_CONFLICTS% }"
}

# Public vs NAT IP drives SIP signalling defaults.
detect_ip() {
  DETECT_LOCAL_IP="$(ip route get 1.1.1.1 2>/dev/null | awk '/src/{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)"
  DETECT_PUBLIC_IP=""
  if have curl; then
    DETECT_PUBLIC_IP="$(curl -fsS --max-time 4 https://api.ipify.org 2>/dev/null || true)"
  fi
  DETECT_BEHIND_NAT="unknown"
  if [[ -n "${DETECT_PUBLIC_IP}" && -n "${DETECT_LOCAL_IP}" ]]; then
    [[ "${DETECT_PUBLIC_IP}" == "${DETECT_LOCAL_IP}" ]] && DETECT_BEHIND_NAT="no" || DETECT_BEHIND_NAT="yes"
  fi
}

# Is LinuxPBX already installed here? (drives the idempotency menu, §3)
detect_existing() {
  DETECT_EXISTING="no"
  [[ -d "${INSTALL_DIR}/current" || -f "${DATA_DIR}/.env" ]] && DETECT_EXISTING="native"
  if [[ "${DETECT_DOCKER}" == "yes" ]] && docker ps -a --format '{{.Names}}' 2>/dev/null | grep -q '^linuxpbx'; then
    DETECT_EXISTING="docker"
  fi
}

detect_all() {
  detect_os; detect_arch; detect_resources; detect_virt
  detect_docker; detect_firewall; detect_port_conflicts; detect_ip; detect_existing
}

detect_supported() {
  case "${DETECT_OS_ID}" in
    ubuntu) [[ "${DETECT_OS_VERSION}" == 24.04 || "${DETECT_OS_VERSION}" == 26.04 ]] ;;
    rocky|almalinux|rhel) [[ "${DETECT_OS_VERSION%%.*}" -ge 9 ]] 2>/dev/null ;;
    *) return 1 ;;
  esac
}

detect_summary() {
  info "System detected"
  printf '   %-14s %s\n' "OS"        "${DETECT_OS} ${DETECT_OS_VERSION} (${DETECT_ARCH})"
  printf '   %-14s %s\n' "CPU / RAM" "${DETECT_CPU} vCPU / ${DETECT_MEM_MB} MB"
  printf '   %-14s %s\n' "Disk free" "${DETECT_DISK_GB} GB on /"
  printf '   %-14s %s\n' "Virt"      "${DETECT_VIRT} (container: ${DETECT_CONTAINER})"
  printf '   %-14s %s\n' "Docker"    "engine=${DETECT_DOCKER} compose=${DETECT_COMPOSE}"
  printf '   %-14s %s\n' "Firewall"  "${DETECT_FIREWALL}"
  printf '   %-14s %s\n' "Public IP" "${DETECT_PUBLIC_IP:-unknown} (behind NAT: ${DETECT_BEHIND_NAT})"
  [[ -n "${DETECT_PORT_CONFLICTS}" ]] && warn "Ports already in use: ${DETECT_PORT_CONFLICTS} — LinuxPBX needs 80/443/5060-5061."
}
