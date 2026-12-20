#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
expected_version=${1:?}; expected_commit=${2:?}
for attempt in {1..60}; do
  host=$(kubectl get ingress cloudcart -n "$NAMESPACE" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
  if [[ -n $host ]] && curl --connect-timeout 3 --max-time 5 -fsS "http://$host/api/info" > reports/live-info.json; then
    if jq -e --arg v "$expected_version" --arg c "$expected_commit" '.version==$v and .commit==$c and .ready==true' reports/live-info.json >/dev/null; then
      curl --max-time 5 -fsS -H 'Content-Type: application/json' -d '{"items":[{"id":"lamp","quantity":1}]}' "http://$host/api/quote" | jq -e '.total==159800' >/dev/null
      printf 'CloudCart URL: http://%s\n' "$host" | tee reports/application-url.txt
      exit 0
    fi
  fi
  sleep 3
done
echo 'The ALB did not serve the expected release in time.' >&2
exit 1
