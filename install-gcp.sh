#!/usr/bin/env bash
# install-gcp.sh — Google Compute Engine (metadata server).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=install-cloud-common.sh
. "${SELF_DIR}/install-cloud-common.sh"
PUBLIC_IP="$(meta "http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip" "Metadata-Flavor: Google")"
cloud_run_native "Google Cloud" "${PUBLIC_IP}" \
  "create VPC firewall rules for 80,443,5060-5061 and UDP 16384-32768 with the instance's network tag."
