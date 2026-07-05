#!/usr/bin/env bash
# install-azure.sh — Azure VM (Instance Metadata Service).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=install-cloud-common.sh
. "${SELF_DIR}/install-cloud-common.sh"
PUBLIC_IP="$(meta "http://169.254.169.254/metadata/instance/network/interface/0/ipv4/ipAddress/0/publicIpAddress?api-version=2021-02-01&format=text" "Metadata:true")"
cloud_run_native "Azure" "${PUBLIC_IP}" \
  "add inbound rules to the Network Security Group for 80,443,5060-5061 and UDP 16384-32768."
