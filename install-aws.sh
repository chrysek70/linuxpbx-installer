#!/usr/bin/env bash
# install-aws.sh — AWS EC2. Uses IMDSv2 for the public IP SIP must advertise.
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=install-cloud-common.sh
. "${SELF_DIR}/install-cloud-common.sh"
TOKEN="$(curl -fsS --max-time 3 -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null || true)"
PUBLIC_IP="$(meta "http://169.254.169.254/latest/meta-data/public-ipv4" "X-aws-ec2-metadata-token: ${TOKEN}")"
cloud_run_native "AWS EC2" "${PUBLIC_IP}" \
  "open 80,443,5060-5061 and UDP 16384-32768 in the instance Security Group."
