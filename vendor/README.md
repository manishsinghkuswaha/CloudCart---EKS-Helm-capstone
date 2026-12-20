# Upstream AWS Load Balancer Controller policy

`lbc-iam-policy.json` was retrieved from:

https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.6.3/docs/install/iam_policy.json

The corresponding controller license is included as `LBC-LICENSE`. The infra pipeline installs chart 3.6.3, whose appVersion was checked as v3.6.3. If upgrading the controller, review/update its policy and chart version together, then rehearse reconciliation and teardown. The policy is the upstream controller policy, not a claim of a minimal policy for this storefront alone.
