#!/usr/bin/env bash
set -euo pipefail
image=$(jq -er .localImage reports/candidate.json)
docker run --rm \
  --mount type=bind,source=/var/run/docker.sock,target=/var/run/docker.sock,readonly \
  --mount type=volume,source=capstone_trivy_cache,target=/root/.cache/trivy \
  aquasec/trivy:0.77.0 image --image-src docker --platform linux/amd64 --scanners vuln --severity HIGH,CRITICAL \
  --exit-code 1 --timeout 10m --format json "$image" > reports/trivy.json
