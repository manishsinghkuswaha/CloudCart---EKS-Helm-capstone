# Instructor setup and execution

Run commands from the repository root in VS Code unless a step explicitly says EC2/SSM. Prerequisites: approved AWS CLI sign-in, Terraform, Git, jq, Node 24+, kubectl matching the cluster, Helm 4, Docker Desktop for local image checks, and the AWS Session Manager plugin. Do not share AWS keys or access tokens in class/chat. Use a public GitHub repository containing only this nonsensitive classroom source; private-source bootstrap authentication is an extension.

Check capacity before class: this configuration needs 6 Standard On-Demand vCPUs at steady state (2 for Jenkins plus 2 × 2 for workers). Allow at least 8 available vCPUs for node-update headroom, plus any other account usage. It also needs two Elastic IPs and capacity for an EKS cluster and ALB. These are required capacities, not claims about an account's default quotas.

## 1. Publish the source repository before bootstrap

Create an empty public classroom repository, then:

```bash
git init -b main
git add .
git commit -m "Add Session 24 EKS Helm capstone"
git remote add origin https://github.com/YOUR_USERNAME/devops49-session24-capstone.git
git push -u origin main
```

Use the real repository URL. The bootstrap EC2 host clones this repository to build its CI images. Never commit tfstate, tfvars, plan binaries or AWS credentials; `.gitignore` excludes those files.

## 2. One-time bootstrap (before class)

Check your intended account explicitly:

```bash
aws sts get-caller-identity
aws eks describe-cluster-versions --region ap-south-1 --query 'clusterVersions[?clusterVersion==`1.37`]'
cp infra/bootstrap/terraform.tfvars.example infra/bootstrap/terraform.tfvars
```

Edit `terraform.tfvars`: real account ID, repository URL and your current public IPv4 address as `/32`. Keep Mumbai as the Region. The provider's allowed-account list prevents applying with another account identity.

```bash
terraform -chdir=infra/bootstrap init
terraform -chdir=infra/bootstrap plan -out=bootstrap.tfplan
terraform -chdir=infra/bootstrap apply bootstrap.tfplan
bash ci/configure-environment.sh
```

Review `config/environment.json`, then commit/push it. It contains resource names, account ID, role ARNs and public CIDRs, **no authentication secrets**. Both Jenkins jobs read it. If the classroom repo must hide this metadata, inject the same JSON as a Jenkins managed/secret file via `CAPSTONE_CONFIG` instead of committing it.

```bash
git add config/environment.json
git commit -m "Configure the classroom AWS environment"
git push
bash ci/migrate-bootstrap-state.sh
```

The last command switches bootstrap state from its initial local backend into the newly created versioned S3 bucket; review the migration prompt. Keep the generated backend file and local state backups private. Platform state uses a separate S3 key, `platform/dev.tfstate`; S3 native `.tflock` locking is enabled. No DynamoDB lock table is required.

Do not rerun the initial local-backend instructions in a second checkout after migration without configuring the same remote backend first. Losing the backend configuration can make Terraform propose recreating existing resources.

## 3. Reach Jenkins through SSM

Get the exact host ID:

```bash
terraform -chdir=infra/bootstrap output -raw ci_instance_id
```

Use that ID in terminal A:

```bash
aws ssm start-session --region ap-south-1 --target YOUR_INSTANCE_ID \
  --document-name AWS-StartPortForwardingSession \
  --parameters '{"portNumber":["8080"],"localPortNumber":["8080"]}'
```

Keep it running. Open http://127.0.0.1:8080. Use another local port in the JSON if your laptop's 8080 is busy. No EC2 inbound SSH or Jenkins port is opened; the security group has outbound access only.

In terminal B, start a normal SSM shell on that host:

```bash
aws ssm start-session --region ap-south-1 --target YOUR_INSTANCE_ID
```

Inside the EC2 session:

```bash
sudo -i
tail -n 50 /var/log/cloud-init-output.log
docker ps
docker exec capstone-jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Cloud-init downloads/builds images before starting Jenkins; wait for that to finish. A first-time image build can take several minutes. In the wizard, plugins are already included in the controller image; choose the plugin selection path and avoid reinstalling an unnecessary full suggested set. Create an administrator named **`capstone-admin`** with your own password; this username is the saved-plan approver in the infrastructure Jenkinsfile. Complete setup.

## 4. Register the build agent

Manage Jenkins → Nodes → New Node:

| Field | Value |
|---|---|
| Name | capstone-agent |
| Type | Permanent Agent |
| Executors | 1 |
| Remote root | /home/jenkins/agent |
| Labels | capstone |
| Usage | Only jobs matching this label |
| Launch method | Launch agent by connecting it to the controller |

Save and copy the node's connection secret privately. In the EC2 SSM shell:

```bash
cd /opt/capstone
bash ci/start-agent.sh
```

Paste the secret at the hidden prompt. Wait for the node to show online. Then set **Built-In Node executors to 0**. The agent uses host networking on this dedicated Linux CI host: its localhost reaches Jenkins's loopback port, and IMDSv2 instance-profile authentication works without increasing the metadata hop limit. The controller does not mount the Docker socket. The agent does, so trusted build code has broad control of this Docker Engine; do not accept untrusted pull-request execution on this class host. Two role names alone do not form strong isolation when the same trusted agent can assume both roles.

## 5. Create the two Pipeline jobs

Create ordinary Pipeline jobs (not Multibranch for this runbook). Both use Pipeline script from SCM → Git → the repository HTTPS URL → branch specifier `*/main`. Public read access needs no checkout token.

| Job | Script Path |
|---|---|
| capstone-infra | ci/Jenkinsfile.infra |
| capstone-app | ci/Jenkinsfile.app |

The application pipeline uses SCM polling every two minutes. First run registers its parameters and trigger. In a monorepo, any detected commit can cause an app run. Optionally use Git's additional behaviour “Polling ignores commits in certain paths” with included regions `app/.*`, `charts/cloudcart/.*`, `ci/.*`, `config/environment.json` (one regex per line). Infrastructure has no automatic apply trigger. Never run both jobs on another agent without reviewing workspace/serialization/role assumptions.

Warm Trivy's DB from the EC2 shell before class:

```bash
docker pull aquasec/trivy:0.77.0
docker run --rm --mount type=volume,source=capstone_trivy_cache,target=/root/.cache/trivy \
  aquasec/trivy:0.77.0 image --download-db-only
```

For a rehearsal, run the full platform/app once and destroy the platform afterward. Keep bootstrap Jenkins, downloaded images and scanner cache. This validates account permissions and prevents live-class discovery of quotas or image-policy findings.

## 6. Infrastructure pipeline, live in class

1. Run capstone-infra once with ACTION=plan to register parameters and inspect `terraform-plan.txt`.
2. Build with Parameters → ACTION=apply.
3. Open the new saved plan artifact. Approve that plan as capstone-admin.
4. While AWS provisions EKS/nodes, teach source, Dockerfile, Helm and the app pipeline using the mentor timeline.
5. The final platform stage installs the versioned AWS LB Controller and creates the application namespace.
6. Inspect `infrastructure-outputs.json`, Ready nodes, and the successful platform Helm release.

Resources: two public + two private subnets across two AZs, one classroom NAT gateway, EKS, two private AL2023 managed workers, managed add-ons, Pod Identity roles/associations, ECR, logs, EKS IAM access entries. The cluster's public Kubernetes endpoint is limited to the CI Elastic IP and instructor /32; nodes use its private endpoint. This design does not rely on a changing laptop egress IP for the CI job.

## 7. Application pipeline and first release

After the infrastructure job has fully succeeded, run capstone-app with ACTION=deploy, APP_THEME=emerald, FAIL_READINESS=false.

Show the stages: unit/API tests → chart lint → image build → actual container HTTP test → Trivy HIGH/CRITICAL gate → ECR push → Helm deploy by digest → ALB HTTP version/quote verification.

Open `application-url.txt` from the build artifacts, then visit that URL. Add products to the bag, calculate a quote, and show version/commit/Pod in the release banner. The ALB hostname does not require Route53 or a domain. Classroom traffic is HTTP and contains no login/payment/customer data; add ACM/HTTPS and an owned domain before extending this into a real customer application.

The app role can publish only to the class ECR repository and has EKS edit access only within cloudcart. It cannot provision EKS or run Terraform. The infrastructure role has broader provisioning and cluster-admin permissions for platform setup. The class provisioning policy uses some wildcard create/describe actions required by the APIs; it is not a production permission boundary.

## 8. New version through CI/CD

Change `app/package.json` version from 1.0.0 to 1.1.0 and edit a visible sentence in `app/public/index.html`. Commit and push. Polling schedules the next app pipeline; inspect its SCM cause and source commit. Use Build Now only if you deliberately want to demonstrate a manual trigger instead.

The pipeline builds once, tests/scans that image, adds an ECR tag including the source commit and build number, reads the registry digest, packages the chart, and deploys repository@digest. No production rebuild occurs. Watch old/new Pods during the rolling update; maxUnavailable=0, readiness probes, and ALB readiness-gate integration reduce disruption. Availability still depends on healthy nodes, capacity, endpoint registration, and configuration; measure requests rather than promising an absolute zero-error rollout.

## 9. Failed release and rollback

First ensure a healthy release already exists. Build with Parameters → ACTION=deploy → FAIL_READINESS=true. The candidate still has a healthy process, but `/ready` returns 503. The candidate cannot satisfy deployment readiness. Helm waits up to 3 minutes and attempts rollback to the previous successful release; Jenkins stays failed. Reopen the storefront and inspect the previous version and Helm history.

The failed candidate image can remain in ECR for investigation. Pushing an image is not a deployment success. `--rollback-on-failure` covers Helm upgrade failure; a separate HTTP smoke failure after Helm succeeds is explicitly handled by the release script, which rolls back if a previous successful revision exists. First-install failures have no prior release to restore.

For manual rollback, run ACTION=status, inspect `helm-history.json`, then ACTION=rollback with a previously successful revision. The script rejects invalid/failed target revisions. Rollback does not rebuild or re-push images. Follow with a reviewed fix-forward commit; Git still contains the latest source after an operational rollback.

## 10. Teardown, in the correct order

1. Stop creating source commits and disable the app job's polling trigger/job during cleanup.
2. App job ACTION=uninstall. Wait for the Ingress finalizer/controller to remove the ALB.
3. Infra job ACTION=destroy. The preflight rejects destruction while the Helm release/Ingress still exists. Review/approve the saved destroy plan. It deletes the platform, workers, NAT/EIP, and the class ECR repository including its images.
4. Bootstrap Jenkins and its state bucket are separate and survive. Download needed build artifacts before deleting the CI host.
5. To remove remaining billable CI compute/EIP/EBS, set `enable_ci_host=false` in bootstrap tfvars and review/apply that change from VS Code using the migrated bootstrap backend. This terminates Jenkins and removes its root disk, including local Docker volumes and Jenkins history.
6. The protected state bucket, IAM roles and zero-charge VPC primitives remain. Keep state for audit/recovery; removing the bucket requires an intentional separate retention decision. S3 storage can still incur small charges.

If an Ingress is stuck terminating, inspect LB-controller logs and AWS resources before proceeding. Do not force-remove its finalizer and then destroy the cluster: that can orphan the ALB and its network resources. Do not use account-wide delete/prune commands.

## Troubleshooting guide

| Symptom | First checks |
|---|---|
| SSM host absent | Instance profile, cloud-init/network route, SSM agent readiness, local Session Manager plugin |
| Jenkins agent offline | Exact connection secret/name, controller running, start-agent command, Java version |
| STS AccessDenied | EC2 instance role trust/assume policy, agent host networking/IMDSv2, target account config |
| Terraform IAM failure | Missing sandbox provisioning permission or required service-linked-role permission; inspect exact API/action |
| Nodes fail to join | Private subnet NAT/route, CNI/Pod Identity, node IAM, cluster endpoint/security groups |
| LB controller cannot find VPC | platform.sh passes explicit region and VPC ID; do not increase node IMDS hop limit |
| Ingress has no hostname | LB-controller health/logs, Pod Identity association, subnet tags, ALB quotas |
| Helm forbidden | App EKS access entry/scope and namespace created by infrastructure job |
| ImagePullBackOff | ECR digest exists, node pull permissions, NAT connectivity, amd64 image/platform match |
| New Pods not Ready | app.ready flag, /ready response, resource limits/capacity, ALB readiness gate |
| Trivy red | Inspect real CVEs or scanner connectivity. Remediate and rebuild; do not suppress the exit code |
| Terraform destroy blocked | Complete app uninstall and Ingress/ALB finalization first |

No AWS deployment has been performed by the assistant. A successful Terraform validate is a configuration check, not an account authorization/quota or live provisioning test.
