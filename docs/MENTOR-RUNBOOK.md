# Session 24: 140-minute mentor runbook

## What to prepare before students arrive

Complete the bootstrap, Jenkins/agent setup, source repository, provider/image/plugin downloads and scanner DB warm-up. Rehearse one full deployment in the actual sandbox account, remediate actual gate findings, then destroy only the platform. Keep Jenkins/bootstrap and caches. Do not begin class with EKS already provisioned if you intend to demonstrate live creation. Keep a recording of your rehearsal for AWS service-delay contingencies; describe any fallback honestly.

AWS creation/deletion times vary. The schedule overlaps provisioning with teaching and leaves buffer, but no code can guarantee AWS will finish in a fixed classroom window. Start cleanup early; supervise any deletion still running after the session.

| Minute | Instructor action | Student learning |
|---|---|---|
| 0–10 | Show the local storefront and architecture; identify two jobs and artifact ownership | Separate infrastructure lifecycle from release lifecycle |
| 10–20 | Run infra apply, inspect saved plan, approve it | Terraform state, locking, planned changes and approval |
| 20–45 | While EKS provisions, read app Dockerfile, chart and pipeline; run local tests | Work in parallel with slow control-plane provisioning |
| 45–55 | Verify nodes, platform Helm release, app namespace/access | EKS readiness and IAM authorization are distinct checks |
| 55–75 | Run first application pipeline and open ALB storefront | Build once → test → scan → ECR digest → Helm → HTTP evidence |
| 75–90 | Commit v1.1.0, show automatic trigger and rolling update | Source change becomes a visible version through CI/CD |
| 90–105 | Inject FAIL_READINESS and inspect failed upgrade/rollback | Process health, readiness, Helm wait and failure propagation |
| 105–115 | Manual rollback and artifact trace; begin app uninstall | Recover using an existing artifact and release history |
| 115–135 | Run infra destroy; while it works, discuss interviews and cleanup | Finalizers, ALB dependencies, separate bootstrap ownership |
| 135–140 | Verify completion/status and recap | Evidence, remaining resources and next steps |

## Opening script

“Today we are connecting the tools you already know. Terraform creates the platform. Docker creates the application artifact. Jenkins coordinates the checks. Helm releases that artifact into EKS. Every successful deployment should tell us which commit, image digest and Helm revision reached the browser.”

## Whiteboard 1: two lifecycles

```text
Infrastructure repository paths         Application repository paths
              |                                      |
              v                                      v
       Jenkins infra job                       Jenkins app job
       plan → approve → apply                 test → build → scan
              |                                      |
              v                                      v
       VPC + EKS + ECR                         ECR image @ digest
       IAM + LB controller                           |
              |                                      v
              +------------------------------ Helm release
                                                     |
                                                     v
                                               Application Pods
```

Ask: “Do we need to recreate EKS for every code change?” Let students identify the boundary before answering.

## Whiteboard 2: the request path

```text
Browser → public ALB → target group → private Pod IP:8080
                         ^
                         |
              Ingress + Service describe routing

Jenkins agent → EKS API (restricted public endpoint)
Workers      → EKS API (private endpoint)
Workers      → NAT → ECR/AWS endpoints for required egress
```

Clarify that the Service/Ingress are Kubernetes resources; the ALB is an AWS resource reconciled by the controller. The CI host is outside the EKS cluster so it survives cluster teardown.

## Whiteboard 3: rolling update versus failed release

```text
Healthy rollout:  old Ready → new Ready → old removed
Readiness failure: old Ready → new NotReady → Helm timeout → rollback
```

Explain why maxUnavailable=0 and enough capacity matter. Liveness checks whether a process should restart; readiness controls whether a Pod should serve traffic. Our injected failure keeps /health=200 and makes /ready=503, so it demonstrates readiness rather than a crash.

## Classroom demonstrations

1. **Prove useful application behaviour:** filter products, add to bag, calculate a quote. Prices are server-controlled; tests reject invalid quantities and duplicate/unknown products.
2. **Prove the artifact identity:** open archived release.json, its commit/digest, the deployment image reference, and the browser release banner. A Git commit identifies source, a digest identifies an image, and a Helm revision identifies release history.
3. **Prove automation:** push v1.1.0 and let polling start the app pipeline. It checks normal main-branch source. Infrastructure apply stays explicit and approved.
4. **Prove the failure boundary:** inject failed readiness after a healthy release. Show the pipeline is red even though an image was pushed. Verify rollback using both Helm history and the browser.
5. **Prove separation:** select app rollback. No Terraform plan/apply, Docker build or image push runs for that action.
6. **Prove cleanup:** delete the app first, then Terraform infrastructure. The independent Jenkins host remains able to finish the destroy job.

## Questions that make students reason

**1. Same Git commit, different image digest: is that necessarily a bug?**
No. Mutable base tags, resolved dependencies or build inputs can change output. Deploy the tested digest and retain provenance; source SHA alone is not a binary identity.

**2. Terraform apply passed. Why can the app still get Kubernetes Forbidden?**
Infrastructure existence and workload authorization are different. EKS access entries, namespace scope and the identity used by Helm must all line up.

**3. Helm says deployed, but the browser fails. What was not proven?**
Resource readiness alone does not prove public DNS/ALB routing or correct application behaviour. That is why the pipeline adds an HTTP version/quote smoke check and handles its failure.

**4. Why is Jenkins not inside the EKS cluster it creates?**
It would create a bootstrap dependency and could disappear during cluster destruction or an outage, taking the recovery pipeline with it.

**5. The new process returns /health=200. Should it receive traffic?**
Only if readiness and load-balancer health conditions also pass. Process liveness and traffic readiness answer different questions.

**6. Rollback fixes the release. Has it fixed a compromised secret or a database migration?**
No. Our stateless demo makes rollback simple. External state, irreversible migrations and credential rotation require additional recovery procedures.

**7. Why not let Terraform manage the application's Deployment and also run Helm upgrades from another pipeline?**
Two owners would compete over the same desired state. This project assigns platform ownership to Terraform/infrastructure automation and application release ownership to Helm/application automation.

**8. Why can an app-role namespace policy still be insufficient isolation on a shared CI host?**
If trusted build code can control the engine or assume the infrastructure role, the host is a broader trust boundary. Separate roles improve responsibility and auditability; strong isolation also needs separated workers/credentials and source trust controls.

## Assignment

Have students submit a diagram, infrastructure plan, first successful deployment, v1.1.0 release evidence, a failed-readiness rollback, commit/digest/revision mapping, and teardown evidence. Grade the explanation of failures and boundaries, not only a green screenshot.
