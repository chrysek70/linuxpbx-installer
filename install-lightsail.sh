#!/usr/bin/env bash
# install-lightsail.sh — AWS Lightsail (same metadata as EC2; different firewall UI).
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# shellcheck source=install-cloud-common.sh
. "${SELF_DIR}/install-cloud-common.sh"
TOKEN="$(curl -fsS --max-time 3 -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null || true)"
PUBLIC_IP="$(meta "http://169.254.169.254/latest/meta-data/public-ipv4" "X-aws-ec2-metadata-token: ${TOKEN}")"
cloud_run_native "AWS Lightsail" "${PUBLIC_IP}" \
  "add the ports under the instance Networking tab (Lightsail firewall, not a Security Group)."
