# DevOps 49 · Session 24
# CI/CD Capstone: CloudCart on Amazon EKS

A complete classroom source repository with two Jenkins pipelines: Terraform provisions the platform; the application pipeline tests, builds, scans, publishes to ECR, and deploys with Helm. Default Region: **ap-south-1 (Mumbai)**.

Start with [SETUP](docs/SETUP.md), then use the [140-minute mentor runbook](docs/MENTOR-RUNBOOK.md). Architecture, ownership, authentication, failure handling, and limitations are in [DESIGN](docs/DESIGN.md).

## What students will build

**CloudCart** is a responsive storefront with product filters, a browser-persisted shopping bag, a server-calculated quote, and a live release banner showing application version, Git commit and Pod hostname. Its API uses Node.js built-ins, so it has no npm dependencies. The catalog is source-controlled; the bag lives in browser localStorage. This capstone intentionally has no database, payment gateway, or user accounts, keeping teaching time on deployment. Those can be a later persistence/security extension.

```mermaid
flowchart LR
  G[GitHub repository] --> I[Jenkins infrastructure job]
  I --> P[Terraform plan and approval]
  P --> E[VPC / EKS / ECR / IAM]
  I --> L[Platform Helm: AWS LB Controller]
  G --> A[Jenkins application job]
  A --> T[Unit tests + container test + Trivy]
  T --> R[ECR image digest]
  R --> H[Application Helm release]
  H --> K[EKS Deployment + Service + Ingress]
  U[Browser] --> B[Application Load Balancer]
  B --> K
```

## Two pipelines, distinct responsibilities

| Job | Definition | Main flow |
|---|---|---|
| `capstone-infra` | `ci/Jenkinsfile.infra` | Validate → saved Terraform plan → instructor approval → apply → install platform components |
| `capstone-app` | `ci/Jenkinsfile.app` | Test → build once → container smoke test → vulnerability gate → ECR push → digest-based Helm deploy → HTTP verification |

Infrastructure actions: plan, apply, destroy. Application actions: deploy, rollback, uninstall, status. App deploys can be triggered by polling a source change; infrastructure changes require an explicit approved apply. Both jobs use one dedicated build agent labeled `capstone`.

## Quick local application demo

Requires Node.js 24+; no package installation is needed:

```bash
node --test app/test/*.test.mjs
node app/server.mjs
```

Open http://127.0.0.1:8080. If Jenkins uses that local port, run `PORT=8081 node app/server.mjs` and open port 8081. Ctrl+C stops the local application.

Optional Docker check, from the repository root:

```bash
docker buildx build --platform linux/amd64 --load -t cloudcart:local -f app/Dockerfile .
docker run --rm --name cloudcart-local -p 127.0.0.1:8081:8080 cloudcart:local
```

Open http://127.0.0.1:8081. Images are built for Linux AMD64 to match the EKS node group; an Apple Silicon laptop can use Docker Desktop emulation. The AWS build host is AMD64 and builds natively.

## Repository map

```text
app/                       Web application, Dockerfile, unit/HTTP tests
charts/cloudcart/          Helm Deployment, Service, Ingress, PDB, values/schema
infra/bootstrap/           One-time state bucket, Jenkins EC2 host, pipeline IAM roles
infra/platform/            EKS VPC, private workers, add-ons, ECR, EKS access entries
ci/Jenkinsfile.infra       Infrastructure pipeline
ci/Jenkinsfile.app         Application pipeline
ci/scripts/               Build, scan, AWS role, Terraform, Helm, smoke and diagnostic scripts
config/                    Nonsecret environment configuration
vendor/                    Version-matched upstream LB-controller IAM policy/license
docs/                      Setup, architecture and classroom teaching runbook
```

## Before using AWS

Use a dedicated classroom/sandbox account with sufficient EKS/EC2 quotas and a provisioning identity. Fill your actual account ID, repository URL and public instructor `/32` in the bootstrap tfvars file. AWS credentials come from your existing local AWS sign-in for bootstrap and from the EC2 instance profile/short-lived STS sessions in Jenkins. No AWS access keys belong in Git or Jenkinsfiles.

The one-time bootstrap is necessary because Jenkins and the Terraform state bucket must exist before Jenkins can provision the EKS platform. It is an instructor preparation step, not an application deployment shortcut. The cluster itself is created live by the infrastructure pipeline.

The AWS resources incur charges while present: EKS, worker instances/EBS, Jenkins EC2/EBS, NAT Gateway/EIP, ALB/LCUs, storage, logs and data transfer. Account/Region pricing is not included as a guessed fixed amount. Use the current [AWS Pricing Calculator](https://calculator.aws/) and the teardown procedure in SETUP. The state bucket is intentionally retained.

## Version choices

- EKS/Kubectl 1.37, currently listed in EKS standard support; confirm availability in Mumbai immediately before class.
- Terraform 1.16.4 in the build agent; configuration requires 1.10+ for S3 native locking. AWS provider version is locked in both roots.
- Helm 4.3.3. Deploy commands use `--rollback-on-failure`, not Helm 3's `--atomic` flag.
- LB-controller chart **3.6.3**, app **v3.6.3**, with its matching vendored IAM policy.
- Jenkins 2.580.3/JDK21 and a versioned inbound-agent base; Trivy 0.77.0.
- Application runtime copies only the Node binary from `node:24-alpine3.24` into patched `alpine:3.24`; npm/yarn build tooling is absent from the runtime. `--pull` and `apk upgrade` refresh candidates; only the built, tested image digest is deployed. This is not a claim of fully reproducible builds. Freeze validated CI images before class; OS packages/plugins remain resolution-time inputs.

## Validation boundaries

See `docs/VALIDATION.md` for checks actually completed. Local syntax/configuration checks cannot prove AWS IAM authorization, regional quotas, EKS creation time, or successful ALB provisioning. AWS infrastructure and the Jenkins jobs have not been deployed/executed by the assistant. Complete the pre-class rehearsal in your account before teaching.

## Primary references

- [EKS supported versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)
- [AWS LB Controller with Helm and Pod Identity](https://docs.aws.amazon.com/eks/latest/userguide/lbc-helm.html)
- [EKS access entries](https://docs.aws.amazon.com/eks/latest/userguide/access-entries.html)
- [Terraform S3 backend and native locking](https://developer.hashicorp.com/terraform/language/backend/s3)
- [Helm upgrade behaviour](https://helm.sh/docs/helm/helm_upgrade/)
- [Docker image digests](https://docs.docker.com/dhi/explore/security-concepts/digests/)
