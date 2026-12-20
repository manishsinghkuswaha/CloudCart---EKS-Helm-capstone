# Validation record

This package has been checked locally. It has not been deployed into an AWS account, and neither Jenkins job has been executed against AWS. Rehearse the complete setup before class.

## Completed checks

| Area | Result |
|---|---|
| Application tests | All 5 Node unit/HTTP tests passed, including server-side quote calculation, input validation and readiness behaviour. |
| Application container | Linux AMD64 image built successfully. Actual container HTTP smoke tests passed, including a quote total of 159800 paise. UID 1000, read-only root filesystem and dropped Linux capabilities were checked. |
| Failure exercise | Actual container returned HTTP 200 for `/health` and HTTP 503 for `/ready` when `APP_READY=false`. |
| Vulnerability gate | Trivy 0.77.0 completed successfully with **0 HIGH/CRITICAL findings** for the final validated runtime image, using Alpine 3.24.4. An earlier image failed the gate; the runtime was changed and rescanned. This is a scan snapshot, not a guarantee about future builds or other severities. |
| Terraform | Formatting, backend-disabled initialization and validation passed for both roots. AWS provider lock files are included. |
| Terraform mock plans | Both mock-provider plan tests passed. They check selected resource configuration without making AWS API calls. |
| Helm | Chart lint and rendered-manifest checks passed, including image digest references, readiness configuration and rolling-update settings. |
| Pipeline shell contracts | All 6 stubbed contract tests passed: digest deployment, failure propagation, HTTP-failure rollback, manual rollback validation, pushing the already-tested image, and STS temporary-file cleanup. These are not live Jenkins/AWS integration tests. |
| CI agent | Linux AMD64 agent image built successfully. Runtime tool checks passed: Node 24.24.0, Terraform 1.16.4, Helm 4.3.3, kubectl 1.37.0, AWS CLI 2.43.7, Docker 29.10.2, Buildx 0.39.1 and jq 1.7. Agent runs as UID 1000. |
| Supporting files | Shell syntax and JSON checks passed. Versioned tool download endpoints and the selected LB-controller chart were checked. |

## Still requires your AWS rehearsal

- Bootstrap cloud-init and Jenkins controller image/plugin installation.
- Jenkins job loading, approvals, SCM polling and agent connection.
- Real IAM authorization, service-linked roles, quotas and regional version availability.
- Terraform AWS plan/apply, EKS node readiness and Pod Identity reconciliation.
- LB-controller installation, ALB target health, public HTTP smoke test and live Helm rollback.
- Browser interaction and appearance; the UI has not been visually verified in a browser.
- Ordered application/platform teardown and removal of CI compute.

The class timetable overlaps instruction with AWS creation/deletion. Provisioning duration is controlled by AWS and cannot be guaranteed to finish in a fixed interval. Complete a rehearsal, warm downloads, and keep build evidence before the 140-minute class.

## Repeat selected checks

From the repository root:

```bash
node --test app/test/*.test.mjs
python3 tests/pipeline_contracts.py
helm lint charts/cloudcart
terraform fmt -check -recursive infra
terraform -chdir=infra/bootstrap init -backend=false
terraform -chdir=infra/bootstrap validate
terraform -chdir=infra/bootstrap test
terraform -chdir=infra/platform init -backend=false
terraform -chdir=infra/platform validate
terraform -chdir=infra/platform test
```

Run backend-disabled checks in a disposable checkout, before migrating state. Follow SETUP for real backend configuration. Do not change the backend of an active deployment merely to run tests.
