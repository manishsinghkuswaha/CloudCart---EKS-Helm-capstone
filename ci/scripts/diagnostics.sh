#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
aws eks update-kubeconfig --name "$CLUSTER" --region "$AWS_REGION"
helm history cloudcart -n "$NAMESPACE" -o json > reports/helm-history.json || true
kubectl get deployment,pods,service,ingress -n "$NAMESPACE" -o wide > reports/resources.txt || true
kubectl get events -n "$NAMESPACE" --sort-by=.metadata.creationTimestamp > reports/events.txt || true
kubectl logs -n "$NAMESPACE" -l app.kubernetes.io/name=cloudcart --all-containers --tail=60 > reports/app-logs.txt || true
