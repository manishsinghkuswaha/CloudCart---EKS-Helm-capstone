# Design and ownership

## Chosen scope

One stateless Node storefront image, one EKS cluster, one application namespace and one Helm release in Mumbai. Two private managed workers span two AZs. Public subnets host the ALB and NAT. One NAT is a classroom cost/complexity tradeoff; production commonly uses per-AZ egress or appropriate endpoints. There is no RDS, Redis or data migration in the core capstone.

## Bootstrap versus infrastructure versus application

| Layer | Owner | Kept through app releases? |
|---|---|---|
| S3 state bucket, Jenkins EC2/EIP, base/pipeline roles | Bootstrap Terraform, instructor | Yes |
| EKS VPC/subnets/NAT, cluster, workers, add-ons, ECR, access entries, controller IAM | Platform Terraform in infra job | Yes |
| LB Controller installation and namespace preparation | Infrastructure job via Helm/kubectl | Yes |
| Application Deployment/Service/Ingress/PDB | App Helm release | Updated per release |
| ALB/target groups/security-group integration | AWS LB Controller from the Ingress | Reconciled with app lifecycle |

The infrastructure job manages platform components, but it does not own application chart resources. The application job does not read Terraform state and needs no access to the backend bucket; environment names are handed over through a nonsecret config file. Chart packaging/release metadata are archived per Jenkins build. Large artifact retention/storage should be externalized beyond this class.

## Authentication

The instructor uses an approved existing AWS login for bootstrap; the provider checks the account allowlist. CI EC2 has an instance profile with SSM and permission to assume exactly two pipeline roles. Short-lived STS credentials are loaded into a private temporary directory/environment only for the relevant script. EKS API access uses IAM access entries rather than editing aws-auth. The app role gets namespace-scoped AmazonEKSEditPolicy. The infra role gets cluster admin to install platform resources. Nodes pull ECR images using the node role. CNI and LB Controller receive separate Pod Identity roles restricted by cluster/namespace/service-account session tags. Workload Pods do not mount a Kubernetes token and need no AWS role.

The CI agent uses Linux host networking to access IMDSv2 with hop limit 1. EKS worker launch templates also keep hop limit 1. LBC is explicitly configured with region and VPC ID instead of depending on IMDS discovery. Base CI role access plus Docker socket access make this a trusted classroom worker, not a multi-tenant untrusted build boundary.

## Artifact and deployment guarantees

The source is tested; the resulting image is HTTP-tested and vulnerability-scanned before push. ECR tags are immutable. The pipeline resolves the pushed tag to its registry digest and passes repository@digest into the chart. There is no rebuild after approval. The same pipeline archives candidate.json, release.json, Trivy output, chart package, Helm history, live HTTP info and endpoint evidence. Tagged images are retained for rollback; only untagged old images have a lifecycle expiry rule.

Helm 4 rollback-on-failure covers failed upgrades during wait. The HTTP smoke step verifies the public ALB serves the expected version/commit and a correct quote; if it fails after Helm success, the script explicitly rolls back to the previous revision when one exists. The Jenkins build remains failed so recovery does not erase the failure signal. No previous revision exists for a first installation; do not demonstrate automatic rollback before establishing a healthy baseline.

Config changes are stored directly in Deployment env values, so changing theme/readiness modifies the Pod template and triggers a rollout. Probes, bounded resources, nonroot execution, read-only root filesystem, no elevated capabilities and a PDB provide meaningful deployment defaults. They do not establish application correctness, perfect availability or production compliance.

## Intentional classroom limits

- Public HTTP storefront, no sensitive/customer data; HTTPS/ACM/domain is a next iteration.
- No persistence or migrations; browser storage is client-specific, not a shared server-side database.
- No Jenkins high availability/backup automation; terminating CI loses its local Docker volumes unless separately backed up.
- No untrusted PR execution or shared multi-team CI workers.
- No claim of reproducible dependency resolution: CI base tags/plugins/OS packages must be frozen/rehearsed before class.
- No exact provisioning-time or price guarantee. Confirm quota/version availability and use current AWS pricing.
- Terraform validates structure but cannot prove cloud permissions, controller reconciliation or business-level rollback safety.
