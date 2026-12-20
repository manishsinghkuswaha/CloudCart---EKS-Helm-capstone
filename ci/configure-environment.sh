#!/usr/bin/env bash
set -euo pipefail
terraform -chdir=infra/bootstrap output -json environment > config/environment.json
jq -e '.ci_public_cidr != null and .aws_region=="ap-south-1"' config/environment.json >/dev/null
echo 'Generated nonsecret config/environment.json. Review it, then commit and push it for both Jenkins jobs.'
