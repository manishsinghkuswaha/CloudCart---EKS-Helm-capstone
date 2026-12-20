#!/usr/bin/env bash
set -euo pipefail
source ci/scripts/common.sh
action=${1:?Expected plan, apply, or destroy-plan}
bucket=$(jq -er .state_bucket "$CONFIG")
terraform -chdir=infra/platform init -input=false \
  -backend-config="bucket=$bucket" -backend-config=key=platform/dev.tfstate \
  -backend-config="region=$AWS_REGION" -backend-config=encrypt=true -backend-config=use_lockfile=true
jq '{project,aws_account_id,aws_region,instructor_cidr,ci_public_cidr,kubernetes_version,node_instance_type}' "$CONFIG" > infra/platform/class.auto.tfvars.json
terraform -chdir=infra/platform validate
case "$action" in
  plan) terraform -chdir=infra/platform plan -input=false -out=platform.tfplan ;;
  destroy-plan)
    if terraform -chdir=infra/platform state list | grep -qx 'aws_eks_cluster.main'; then
      aws eks update-kubeconfig --name "$CLUSTER" --region "$AWS_REGION"
      if [[ -n $(kubectl get namespace "$NAMESPACE" --ignore-not-found -o name) ]]; then
        [[ $(helm list -n "$NAMESPACE" --all -o json | jq length) == 0 ]] || { echo 'Run the application UNINSTALL action before destroying infrastructure.' >&2; exit 2; }
        [[ $(kubectl get ingress -n "$NAMESPACE" -o json | jq '.items|length') == 0 ]] || { echo 'Wait for ALB Ingress deletion before destroying EKS.' >&2; exit 2; }
      fi
    fi
    terraform -chdir=infra/platform plan -destroy -input=false -out=platform.tfplan ;;
  apply) terraform -chdir=infra/platform apply -input=false platform.tfplan ;;
  *) exit 2 ;;
esac
if [[ $action != apply ]]; then terraform -chdir=infra/platform show -no-color platform.tfplan > reports/terraform-plan.txt; fi
