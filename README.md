# aws-platform

[![ci](https://github.com/Madesh25/aws-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/Madesh25/aws-platform/actions/workflows/ci.yml)

A small AWS platform built with Terraform: a VPC, an EKS cluster, IAM roles for pods (IRSA), Argo CD for GitOps, and Prometheus with Grafana for monitoring. GitHub Actions deploys it without any stored AWS keys.

Built to be created for a short session and destroyed afterwards. A destroy script checks that nothing billable is left behind.

## Architecture

```mermaid
flowchart LR
  gh[GitHub Actions] -- OIDC, no keys --> role[IAM role]
  role --> tf[Terraform]
  tf --> vpc[VPC: 2 AZs, 1 NAT]
  tf --> eks[EKS + managed node group]
  tf --> argo[Argo CD]
  tf --> irsa[IRSA role + S3 bucket]
  argo -- syncs gitops/ --> mon[Prometheus + Grafana]
  argo -- syncs gitops/ --> demo[s3-reader pod]
  demo -- service account token --> irsa
```

| Piece | Where | What it does |
|---|---|---|
| Remote state, CI role | `bootstrap/` | S3 state bucket and a GitHub OIDC role. Applied once, locally |
| VPC | `terraform/main.tf` | 2 public and 2 private subnets, one NAT gateway |
| EKS | `terraform/eks.tf` | Managed control plane, Spot node group, add-ons, OIDC provider |
| IRSA demo | `terraform/irsa.tf` | A role that one service account can assume, with read access to one S3 bucket |
| Argo CD | `terraform/argocd.tf` | Installed with Helm. Everything else comes from `gitops/` |
| Monitoring | `gitops/apps`, `gitops/values` | kube-prometheus-stack with small resource settings |
| Workflows | `.github/workflows/` | `ci` (checks), `apply` and `destroy` (manual, behind an approval) |
| Teardown | `scripts/destroy.sh` | Destroys, then looks for leftover VPC, NAT, EBS, load balancers and Elastic IPs |

## Design choices

- **IRSA, not access keys.** The demo pod gets AWS permissions through its service account. The role trusts only that one service account.
- **GitHub OIDC, not secrets.** The CI role can only be assumed by jobs that run in the `aws-lab` environment of this repo.
- **No load balancers, no persistent volumes.** Argo CD and Grafana are reached with `kubectl port-forward`, and Prometheus uses short retention on local storage. These are the usual things that survive a destroy and keep billing.
- **Spot nodes and one NAT gateway** keep a session cheap. Use `ON_DEMAND` if you want a steadier demo.
- **GitOps split.** Terraform creates what needs AWS outputs (role ARN, bucket name). Argo CD delivers the workloads.

## Run it

You need an AWS account, Terraform 1.10 or newer, AWS CLI v2 and kubectl.

### 1. Bootstrap (once)
```bash
cd bootstrap
terraform init
terraform apply \
  -var state_bucket_name=<globally-unique-name> \
  -var github_repo=<OWNER>/aws-platform
```
Add `-var create_github_oidc_provider=false` if the account already has a GitHub OIDC provider.
Keep the outputs: `state_bucket` and `github_actions_role_arn`.

### 2. GitHub settings
- Create an environment named `aws-lab` and add yourself as a required reviewer.
- In that environment: secret `AWS_ROLE_ARN` (the role from step 1), variables `TF_STATE_BUCKET` and `AWS_REGION`.

### 3. Deploy
Either run the **apply** workflow, or locally:
```bash
cd terraform
cp backend.hcl.example backend.hcl            # fill in the bucket
cp terraform.tfvars.example terraform.tfvars  # set your IP in cluster_endpoint_public_access_cidrs
terraform init -backend-config=backend.hcl
terraform apply
```
If the workflow created the cluster, add your own IAM ARN to `extra_admin_principal_arns` and apply once more so you can use kubectl.

### 4. Hand over to Argo CD
```bash
$(terraform output -raw configure_kubectl)
scripts/set-repo-url.sh https://github.com/<OWNER>/aws-platform.git
git add gitops && git commit -m "Set repo URL" && git push
kubectl apply -f gitops/root-app.yaml
```

### 5. Check that it works
```bash
kubectl get nodes                                   # 2 nodes Ready
kubectl -n argocd get applications                  # root, kube-prometheus-stack, demo-irsa: Synced and Healthy
kubectl -n demo logs deploy/s3-reader               # shows the assumed role, the bucket listing, and AccessDenied on "aws s3 ls"
$(terraform output -raw grafana_password_cmd)       # then: $(terraform output -raw grafana_port_forward)
```

### 6. Destroy (do not skip)
Run the **destroy** workflow, or `scripts/destroy.sh`. It ends with `Clean. Nothing billable found`, or tells you what to delete by hand.

## Cost

The EKS control plane, the NAT gateway and the EC2 nodes are billed by the hour. A session of a few hours usually costs a few dollars. Check current AWS pricing for your region, and destroy when you finish.

## Known limits

- The CI role has `AdministratorAccess` because Terraform creates VPCs, EKS and IAM roles. For a real account, use a scoped policy and a permissions boundary.
- The Kubernetes API is public. Restrict `cluster_endpoint_public_access_cidrs` to your own IP.
- Floating versions: the `argo-cd` chart (`argocd_chart_version = null`), the kube-prometheus-stack range (`75.*`) and the `amazon/aws-cli` image tag. Pin them for anything beyond a lab.
- Module and provider versions are given as constraints; run `terraform init` and `terraform validate` before an apply.
- Checkov runs in CI in soft-fail mode. Across the repo it flagged 31 checks (245 passed) before I hardened the demo pod, which cut the pod findings from 15 to 5. The rest are accepted for a lab: the admin CI role, S3 versioning, logging, KMS and replication on the throwaway demo bucket, modules not pinned by commit hash, the unpinned `amazon/aws-cli` image tag, and for the demo pod no probes (it is a loop script) and no network policy. Read the report before reusing this outside a lab.

## What this project demonstrates

- A network and EKS cluster defined in Terraform modules, created and destroyed on demand.
- Keyless CI/CD: GitHub Actions assumes an AWS role through OIDC, so no AWS keys are stored anywhere.
- IAM roles for service accounts (IRSA): a pod gets exactly the AWS permissions it needs and nothing more.
- GitOps with Argo CD: the cluster's apps come from this repository.
- Monitoring with Prometheus and Grafana, installed the same way.
- Cost control: a destroy step that checks nothing billable is left behind.

## What a successful run looks like

| Step | You should see |
|---|---|
| Bootstrap | The GitHub OIDC provider and the CI role exist in the account |
| Apply | `kubectl get nodes` lists the EKS nodes as `Ready` |
| Argo CD sync | `kubectl -n argocd get applications` shows every app `Synced` and `Healthy` |
| IRSA demo | `kubectl -n demo logs deploy/s3-reader` shows access allowed on its bucket and denied on the rest, with no keys in the pod |
| Grafana | The cluster dashboards show node and pod metrics |
| Destroy | The `destroy` workflow ends with `Clean. Nothing billable found` |
