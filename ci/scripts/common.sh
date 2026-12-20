#!/usr/bin/env bash
set -euo pipefail
CONFIG=${CAPSTONE_CONFIG:-config/environment.json}
test -f "$CONFIG" || { echo 'Generate config/environment.json from bootstrap outputs, then commit it.' >&2; exit 2; }
export PROJECT=$(jq -er .project "$CONFIG")
export AWS_REGION=$(jq -er .aws_region "$CONFIG")
export AWS_DEFAULT_REGION=$AWS_REGION AWS_PAGER=""
export ACCOUNT_ID=$(jq -er .aws_account_id "$CONFIG")
export CLUSTER=$(jq -er .cluster_name "$CONFIG")
export NAMESPACE=$(jq -er .namespace "$CONFIG")
export ECR_REPO=$(jq -er .ecr_repository "$CONFIG")
export ECR_URL="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPO}"
[[ $ACCOUNT_ID =~ ^[0-9]{12}$ && $PROJECT =~ ^[a-z][a-z0-9-]{2,19}$ && $AWS_REGION == ap-south-1 && $NAMESPACE == cloudcart ]] || { echo 'Invalid classroom environment configuration' >&2; exit 2; }
mkdir -p reports
