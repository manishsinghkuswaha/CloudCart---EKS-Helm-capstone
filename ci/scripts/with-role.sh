#!/usr/bin/env bash
set +x
set -euo pipefail
source ci/scripts/common.sh
role=${1:?Expected infra or app}; shift
[[ $role == infra || $role == app ]] || exit 2
role_arn=$(jq -er ".${role}_role_arn" "$CONFIG")
[[ $role_arn == "arn:aws:iam::${ACCOUNT_ID}:role/${PROJECT}-${role}" ]] || exit 2
private_dir=$(mktemp -d)
trap 'rm -rf "$private_dir"' EXIT
aws sts assume-role --role-arn "$role_arn" --role-session-name "capstone-${BUILD_NUMBER:-manual}" --duration-seconds 3600 > "$private_dir/credentials.json"
AWS_ACCESS_KEY_ID=$(jq -er .Credentials.AccessKeyId "$private_dir/credentials.json")
AWS_SECRET_ACCESS_KEY=$(jq -er .Credentials.SecretAccessKey "$private_dir/credentials.json")
AWS_SESSION_TOKEN=$(jq -er .Credentials.SessionToken "$private_dir/credentials.json")
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export KUBECONFIG="$private_dir/kubeconfig" DOCKER_CONFIG="$private_dir/docker"
mkdir -m 700 "$DOCKER_CONFIG"
[[ $(aws sts get-caller-identity --query Account --output text) == "$ACCOUNT_ID" ]] || exit 2
"$@"
