#!/usr/bin/env bash
#
# install-native.sh — native Linux install (docs/product/06 §3, §4).
# Sets up the LinuxPBX package repo, installs the app + agent + telephony
# engine packages, generates config, migrates, creates the first admin,
# obtains a license, starts services, and health-checks.
#
# Package split (§4): linuxpbx (app) · linuxpbx-agent (privileged daemon,
# linuxpbxd) · linuxpbx-engine-freeswitch (engine + baseline config). The
# engine is a SEPARATE package so the engine-swap story is honest at the
# packaging layer too — customer-facing output never names it.
#
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
# shellcheck source=lib/detect.sh
. "${SELF_DIR}/lib/detect.sh"

require_root
[[ -n "${DETECT_PKG:-}" ]] || detect_all
[[ -n "${DETECT_PKG}" ]] || die "Unsupported package manager. Use the Docker Compose method instead."

REPO_BASE="${LINUXPBX_REPO_URL:-https://packages.linuxpbx.com}"

# ---------------------------------------------------------------- package repo
setup_repo_apt() {
  info "Configuring the LinuxPBX APT repository"
  run "install prerequisites" apt-get update -qq
  run "install transport tools" apt-get install -y -qq curl ca-certificates gnupg
  install -d -m 0755 /etc/apt/keyrings
  curl -fsSL "${REPO_BASE}/apt/linuxpbx.gpg" -o /etc/apt/keyrings/linuxpbx.gpg
  echo "deb [signed-by=/etc/apt/keyrings/linuxpbx.gpg] ${REPO_BASE}/apt stable main" \
    > /etc/apt/sources.list.d/linuxpbx.list
  run "refresh package lists" apt-get update -qq
}

setup_repo_dnf() {
  info "Configuring the LinuxPBX DNF repository"
  cat > /etc/yum.repos.d/linuxpbx.repo <<EOF
[linuxpbx]
name=LinuxPBX
baseurl=${REPO_BASE}/rpm/\$basearch
enabled=1
gpgcheck=1
gpgkey=${REPO_BASE}/rpm/RPM-GPG-KEY-linuxpbx
EOF
}

pkg_install() {
  case "${DETECT_PKG}" in
    apt) DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@" ;;
    dnf) dnf install -y -q "$@" ;;
  esac
}

# --------------------------------------------------------------------- firewall
configure_firewall() {
  info "Firewall — LinuxPBX needs: 80/tcp, 443/tcp, 5060-5061 (SIP), 16384-32768/udp (RTP)"
  if ! confirm "Open these ports on ${DETECT_FIREWALL}?" "Y"; then
    warn "Skipping firewall config — open the ports yourself or calls will fail."
    return 0
  fi
  case "${DETECT_FIREWALL}" in
    firewalld)
      firewall-cmd --permanent --add-port=80/tcp --add-port=443/tcp \
        --add-port=5060-5061/tcp --add-port=5060-5061/udp --add-port=16384-32768/udp
      firewall-cmd --reload ;;
    ufw)
      ufw allow 80/tcp; ufw allow 443/tcp
      ufw allow 5060:5061/tcp; ufw allow 5060:5061/udp; ufw allow 16384:32768/udp ;;
    *)
      warn "No managed firewall detected (${DETECT_FIREWALL}). Ensure the ports above are open upstream." ;;
  esac
}

# ------------------------------------------------------------- install packages
install_packages() {
  case "${DETECT_PKG}" in apt) setup_repo_apt ;; dnf) setup_repo_dnf ;; esac

  info "Installing the telephony services"          # never named as FreeSWITCH
  run "engine package" pkg_install linuxpbx-engine-freeswitch

  info "Installing LinuxPBX and the update agent"
  run "app + agent" pkg_install linuxpbx linuxpbx-agent
}

# -------------------------------------------------------------------- configure
generate_env() {
  info "Generating configuration (all secrets random)"
  install -d -m 0750 "${DATA_DIR}"
  if [[ -f "${DATA_DIR}/.env" ]]; then
    warn "Existing ${DATA_DIR}/.env kept (reconfigure)."
    return 0
  fi
  local db_pass esl_pass app_key
  db_pass="$(rand_hex 24)"; esl_pass="$(rand_hex 24)"
  app_key="base64:$(head -c 32 /dev/urandom | base64)"

  # Provision the local database role/db (idempotent-ish; real package ships helpers).
  if have sudo && id postgres >/dev/null 2>&1; then
    sudo -u postgres psql -tc "SELECT 1 FROM pg_roles WHERE rolname='linuxpbx'" | grep -q 1 || \
      sudo -u postgres psql -c "CREATE ROLE linuxpbx LOGIN PASSWORD '${db_pass}'" >/dev/null
    sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname='linuxpbx'" | grep -q 1 || \
      sudo -u postgres psql -c "CREATE DATABASE linuxpbx OWNER linuxpbx" >/dev/null
  fi

  umask 077
  cat > "${DATA_DIR}/.env" <<EOF
APP_NAME=LinuxPBX
APP_ENV=production
APP_KEY=${app_key}
APP_DEBUG=false
APP_URL=https://${PBX_HOSTNAME:-$(hostname -f 2>/dev/null || hostname)}

LINUXPBX_DEPLOYMENT=native
LINUXPBX_UPDATE_CHANNEL=stable

DB_CONNECTION=pgsql
DB_HOST=127.0.0.1
DB_PORT=5432
DB_DATABASE=linuxpbx
DB_USERNAME=linuxpbx
DB_PASSWORD=${db_pass}

REDIS_HOST=127.0.0.1
QUEUE_CONNECTION=redis

FREESWITCH_CONFIG_PATH=/etc/freeswitch
FREESWITCH_ESL_HOST=127.0.0.1
FREESWITCH_ESL_PORT=8021
FREESWITCH_ESL_PASSWORD=${esl_pass}
EOF
  chown root:linuxpbx "${DATA_DIR}/.env" 2>/dev/null || true
  ok "Wrote ${DATA_DIR}/.env"
}

migrate_and_admin() {
  info "Preparing the database"
  run "migrate" linuxpbx-ctl artisan migrate --force

  local email pass
  email="${ADMIN_EMAIL:-$(ask 'First administrator email' 'admin@example.com')}"
  pass="${ADMIN_PASSWORD:-}"
  if [[ -z "${pass}" ]]; then
    pass="$(rand_hex 9)"
    ADMIN_GENERATED_PASSWORD="${pass}"
  fi
  info "Creating the first administrator (${email})"
  run "create admin" linuxpbx-ctl artisan linuxpbx:admin:create "${email}" "${pass}" || \
    warn "Admin creation returned non-zero (may already exist)."
}

obtain_license() {
  local key="${LICENSE_KEY:-}"
  if [[ -z "${key}" ]] && ! noninteractive; then
    echo "License: leave blank for the free Community edition (2 concurrent calls),"
    echo "or paste a Pro/trial key (LPBX-XXXX-XXXX-XXXX-XXXX)."
    key="$(ask 'License key' '')"
  fi
  if [[ -n "${key}" ]]; then
    info "Activating license"
    linuxpbx-ctl artisan linuxpbx:license:activate "${key}" || \
      warn "Activation failed — the PBX runs on Community limits until you activate in the web UI."
  else
    ok "Running the free Community edition."
  fi
}

start_services() {
  info "Enabling and starting services"
  if have systemctl; then
    systemctl enable --now linuxpbx-engine linuxpbx linuxpbxd >/dev/null 2>&1 || \
      warn "One or more services failed to start — see: journalctl -u linuxpbx"
  fi
}

# ------------------------------------------------------------------------- main
install_packages
configure_firewall
generate_env
migrate_and_admin
obtain_license
start_services

info "Running the health check"
if linuxpbx-ctl healthcheck --pretty; then
  HEALTH="healthy"
else
  HEALTH="needs attention (see above)"
fi

URL="https://${PBX_HOSTNAME:-${DETECT_PUBLIC_IP:-${DETECT_LOCAL_IP:-your-server}}}"
echo
ok "LinuxPBX is running — status: ${HEALTH}"
echo "   ${C_BOLD}URL:${C_RESET}   ${URL}"
echo "   ${C_BOLD}Login:${C_RESET} ${ADMIN_EMAIL:-admin@example.com}"
[[ -n "${ADMIN_GENERATED_PASSWORD:-}" ]] && \
  echo "   ${C_BOLD}Password:${C_RESET} ${ADMIN_GENERATED_PASSWORD}   ${C_YELLOW}(shown once — save it now)${C_RESET}"
echo "   ${C_BOLD}Next:${C_RESET}  attach a domain for automatic TLS — https://linuxpbx.com/docs/tls"
