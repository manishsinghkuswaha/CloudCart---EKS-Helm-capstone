#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
action=${1:?Expected deploy, rollback, uninstall, or status}
aws eks update-kubeconfig --name "$CLUSTER" --region "$AWS_REGION"
case "$action" in
  deploy)
    repo=$(jq -er .repository reports/release.json); digest=$(jq -er .digest reports/release.json)
    version=$(jq -er .version reports/release.json); commit=$(jq -er .commit reports/release.json)
    previous=""
    if [[ $(helm list -n "$NAMESPACE" --all --filter '^cloudcart$' -o json | jq length) != 0 ]]; then
      previous=$(helm history cloudcart -n "$NAMESPACE" -o json | jq -r '[.[] | select(.status=="deployed" or .status=="superseded")] | last | .revision // empty')
    fi
    ready=true; [[ ${FAIL_READINESS:-false} != true ]] || ready=false
    charts=(reports/cloudcart-*.tgz)
    [[ ${#charts[@]} == 1 && -f ${charts[0]} ]] || { echo 'Expected exactly one packaged CloudCart chart.' >&2; exit 2; }
    chart=${charts[0]}
    helm upgrade --install cloudcart "$chart" --namespace "$NAMESPACE" \
      --set-string image.repository="$repo" --set-string image.digest="$digest" \
      --set-string app.version="$version" --set-string app.commit="$commit" \
      --set-string app.theme="${APP_THEME:-emerald}" --set app.ready="$ready" \
      --rollback-on-failure --wait --timeout 3m --history-max 10
    kubectl rollout status deployment/cloudcart -n "$NAMESPACE" --timeout=3m
    # A post-deploy HTTP failure is outside Helm's own wait; roll it back explicitly.
    if ! bash ci/scripts/smoke-release.sh "$version" "$commit"; then
      if [[ -n $previous ]]; then helm rollback cloudcart "$previous" -n "$NAMESPACE" --wait --timeout 3m; fi
      exit 1
    fi
    ;;
  rollback)
    [[ ${ROLLBACK_REVISION:-} =~ ^[1-9][0-9]*$ ]] || { echo 'Supply an existing Helm revision number.' >&2; exit 2; }
    helm history cloudcart -n "$NAMESPACE" -o json | jq -e --argjson r "$ROLLBACK_REVISION" 'any(.[]; .revision==$r and (.status=="deployed" or .status=="superseded"))' >/dev/null || { echo 'Select a previously successful Helm revision.' >&2; exit 2; }
    helm rollback cloudcart "$ROLLBACK_REVISION" -n "$NAMESPACE" --wait --timeout 3m
    ;;
  uninstall)
    helm uninstall cloudcart -n "$NAMESPACE" --ignore-not-found --wait --timeout 5m
    ingress=$(kubectl get ingress cloudcart -n "$NAMESPACE" --ignore-not-found -o name)
    if [[ -n $ingress ]]; then kubectl wait --for=delete ingress/cloudcart -n "$NAMESPACE" --timeout=5m; fi
    ;;
  status) ;;
  *) exit 2 ;;
esac
helm history cloudcart -n "$NAMESPACE" -o json > reports/helm-history.json || true
kubectl get deployment,pods,service,ingress -n "$NAMESPACE" -o wide
