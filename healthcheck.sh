#!/usr/bin/env bash
# healthcheck.sh — thin wrapper over `linuxpbx-ctl healthcheck` (05 §6).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
have linuxpbx-ctl || die "linuxpbx-ctl not found."
exec linuxpbx-ctl healthcheck "$@"
