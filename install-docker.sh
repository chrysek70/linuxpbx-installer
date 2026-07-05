#!/usr/bin/env bash
#
# install-docker.sh — Docker Compose v2 install (docs/product/06 §7).
# Downloads the compose bundle, generates a .env with random secrets, brings
# the stack up, and health-checks. Upgrades later are just:
#     docker compose pull && docker compose up -d
#
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
# shellcheck source=lib/detect.sh
. "${SELF_DIR}/lib/detect.sh"

require_root
detect_all
[[ "${DETECT_DOCKER}" == "yes" && "${DETECT_COMPOSE}" == "yes" ]] \
  || die "Docker Engine + Compose v2 required."

STACK_DIR="${LINUXPBX_STACK_DIR:-/opt/linuxpbx-docker}"
BUNDLE_URL="${LINUXPBX_COMPOSE_URL:-https://linuxpbx.com/docker}"

info "Setting up the compose stack in ${STACK_DIR}"
install -d -m 0750 "${STACK_DIR}"

# Prefer the bundled files (this checkout); fall back to the CDN when piped.
if [[ -f "${SELF_DIR}/docker/docker-compose.yml" ]]; then
  cp "${SELF_DIR}/docker/docker-compose.yml" "${STACK_DIR}/docker-compose.yml"
else
  curl -fsSL "${BUNDLE_URL}/docker-compose.yml" -o "${STACK_DIR}/docker-compose.yml"
fi

if [[ ! -f "${STACK_DIR}/.env" ]]; then
  info "Generating secrets"
  umask 077
  cat > "${STACK_DIR}/.env" <<EOF
APP_KEY=base64:$(head -c 32 /dev/urandom | base64)
APP_URL=https://${PBX_HOSTNAME:-$(hostname -f 2>/dev/null || hostname)}
LINUXPBX_IMAGE_TAG=stable
LINUXPBX_DEPLOYMENT=docker

POSTGRES_DB=linuxpbx
POSTGRES_USER=linuxpbx
POSTGRES_PASSWORD=$(rand_hex 24)

FREESWITCH_ESL_PASSWORD=$(rand_hex 24)
EOF
  ok "Wrote ${STACK_DIR}/.env"
else
  warn "Existing ${STACK_DIR}/.env kept."
fi

info "Pulling images and starting the stack (this can take a few minutes)"
( cd "${STACK_DIR}" && docker compose pull && docker compose up -d )

# The app container's entrypoint runs migrations + first-boot; wait for health.
info "Waiting for the stack to become healthy"
tries=0
until docker compose -f "${STACK_DIR}/docker-compose.yml" exec -T linuxpbx linuxpbx-ctl healthcheck >/dev/null 2>&1; do
  tries=$((tries + 1))
  (( tries > 30 )) && { warn "Still not healthy after 30 tries — check: docker compose -f ${STACK_DIR}/docker-compose.yml logs"; break; }
  sleep 5
done

URL="https://${PBX_HOSTNAME:-${DETECT_PUBLIC_IP:-${DETECT_LOCAL_IP:-your-server}}}"
echo
ok "LinuxPBX (Docker) is up."
echo "   ${C_BOLD}URL:${C_RESET}       ${URL}"
echo "   ${C_BOLD}Stack:${C_RESET}     ${STACK_DIR}"
echo "   ${C_BOLD}Upgrade:${C_RESET}   cd ${STACK_DIR} && docker compose pull && docker compose up -d"
echo "   ${C_BOLD}Admin:${C_RESET}     create the first admin — docker compose exec linuxpbx linuxpbx-ctl artisan linuxpbx:admin:create <email> <password>"
echo "   ${C_BOLD}Next:${C_RESET}      attach a domain for automatic TLS — https://linuxpbx.com/docs/tls"
