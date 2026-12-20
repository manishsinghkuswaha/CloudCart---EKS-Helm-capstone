#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
image=$(jq -er .localImage reports/candidate.json)
tag=$(jq -er .tag reports/candidate.json)
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
docker tag "$image" "$ECR_URL:$tag"
docker push "$ECR_URL:$tag"
digest=$(aws ecr describe-images --repository-name "$ECR_REPO" --image-ids "imageTag=$tag" --query 'imageDetails[0].imageDigest' --output text)
[[ $digest =~ ^sha256:[a-f0-9]{64}$ ]] || exit 2
jq --arg repo "$ECR_URL" --arg digest "$digest" '. + {repository:$repo,digest:$digest}' reports/candidate.json > reports/release.json
helm package charts/cloudcart --destination reports --app-version "$(jq -er .version reports/release.json)"
