#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
commit=$(git rev-parse HEAD)
version=$(node -p 'JSON.parse(require("fs").readFileSync("app/package.json")).version')
tag="${commit:0:12}-${BUILD_NUMBER:?Expected Jenkins BUILD_NUMBER}"
image="${PROJECT}-cloudcart:$tag"
docker buildx build --platform linux/amd64 --load --pull -f app/Dockerfile --label "org.opencontainers.image.revision=$commit" -t "$image" .
jq -n --arg localImage "$image" --arg tag "$tag" --arg commit "$commit" --arg version "$version" '{localImage:$localImage,tag:$tag,commit:$commit,version:$version}' > reports/candidate.json
container="${PROJECT}-test-${BUILD_NUMBER}"
trap 'docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$container" --read-only --cap-drop ALL --security-opt no-new-privileges \
  -e APP_VERSION="$version" -e COMMIT_SHA="$commit" "$image"
docker exec -i "$container" node --input-type=module < ci/scripts/smoke-container.mjs
