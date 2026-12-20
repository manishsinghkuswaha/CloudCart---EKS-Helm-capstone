#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
aws eks update-kubeconfig --name "$CLUSTER" --region "$AWS_REGION"
kubectl wait --for=condition=Ready nodes --all --timeout=10m
vpc=$(terraform -chdir=infra/platform output -raw vpc_id)
helm repo add eks https://aws.github.io/eks-charts --force-update
helm repo update eks
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --namespace kube-system --version 3.6.3 \
  --set-string clusterName="$CLUSTER" --set-string region="$AWS_REGION" --set-string vpcId="$vpc" \
  --set serviceAccount.create=true --set-string serviceAccount.name=aws-load-balancer-controller \
  --rollback-on-failure --wait --timeout 5m
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
kubectl label namespace "$NAMESPACE" pod-security.kubernetes.io/enforce=restricted elbv2.k8s.aws/pod-readiness-gate-inject=enabled --overwrite
kubectl get nodes -o wide
terraform -chdir=infra/platform output -json > reports/infrastructure-outputs.json
