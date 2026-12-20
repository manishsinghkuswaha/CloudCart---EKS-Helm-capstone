#!/usr/bin/env bash
set -euo pipefail
test -f config/environment.json
bucket=$(jq -er .state_bucket config/environment.json)
region=$(jq -er .aws_region config/environment.json)
cat > infra/bootstrap/backend.generated.tf <<'TF'
terraform {
  backend "s3" {}
}
TF
# Interactive migration: review Terraform's prompt; the initial local state stays backed up.
terraform -chdir=infra/bootstrap init -migrate-state \
  -backend-config="bucket=$bucket" -backend-config=key=bootstrap/terraform.tfstate \
  -backend-config="region=$region" -backend-config=encrypt=true -backend-config=use_lockfile=true
