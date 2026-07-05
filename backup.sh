#!/usr/bin/env bash
# backup.sh — thin wrapper over `linuxpbx-ctl backup`.
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=lib/common.sh
. "${SELF_DIR}/lib/common.sh"
require_root
have linuxpbx-ctl || die "linuxpbx-ctl not found."
exec linuxpbx-ctl backup "$@"
