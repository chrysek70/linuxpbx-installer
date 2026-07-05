#!/usr/bin/env bash
# install-digitalocean.sh — DigitalOcean Droplet (metadata service).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=install-cloud-common.sh
. "${SELF_DIR}/install-cloud-common.sh"
PUBLIC_IP="$(meta "http://169.254.169.254/metadata/v1/interfaces/public/0/ipv4/address")"
cloud_run_native "DigitalOcean" "${PUBLIC_IP}" \
  "if you use a DO Cloud Firewall, allow 80,443,5060-5061 and UDP 16384-32768."
