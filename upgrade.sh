#!/usr/bin/env bash
# upgrade.sh — thin wrapper over `linuxpbx-ctl update` (docs/product/06 §3).
# Native: hands off to the agent's update flow (backup → swap → health →
# auto-rollback). Docker: prints the two-command recipe (§7) — we do not do
# docker-in-docker.
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
require_root

if [[ -f /opt/linuxpbx-docker/docker-compose.yml ]]; then
  info "Docker deployment — upgrade with:"
  echo "   cd /opt/linuxpbx-docker && docker compose pull && docker compose up -d"
  exit 0
fi

have linuxpbx-ctl || die "linuxpbx-ctl not found — is the linuxpbx-agent package installed?"
TARGET="${1:-}"
if [[ -z "${TARGET}" ]]; then
  info "Checking for the latest release…"
  TARGET="$(linuxpbx-ctl artisan linuxpbx:update:check --json | sed -n 's/.*"available_version":[[:space:]]*"\([^"]*\)".*/\1/p')"
  [[ -n "${TARGET}" ]] || { ok "Already up to date."; exit 0; }
fi
info "Updating to ${TARGET}"
exec linuxpbx-ctl update "${TARGET}"
