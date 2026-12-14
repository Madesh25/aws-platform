#!/usr/bin/env bash
# Tear everything down and check that nothing billable is left behind.
# Usage: scripts/destroy.sh            (asks for confirmation)
#        scripts/destroy.sh --yes      (no prompt, used by CI)
# Needs: terraform, aws CLI v2, kubectl (optional). Run from any directory.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGION="${AWS_REGION:-eu-central-1}"
CLUSTER="${CLUSTER_NAME:-portfolio-eks}"

if [[ "${1:-}" != "--yes" ]]; then
  read -r -p "Destroy cluster '$CLUSTER' in $REGION? Type 'destroy' to continue: " answer
  [[ "$answer" == "destroy" ]] || { echo "Cancelled"; exit 1; }
fi

echo "1/3 Deleting the Argo CD root app so it removes what it created"
if aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION" >/dev/null 2>&1; then
  kubectl -n argocd delete application root --ignore-not-found --timeout=180s || true
else
  echo "    cluster not reachable, skipping"
fi

echo "2/3 terraform destroy"
cd "$ROOT/terraform"
terraform destroy -auto-approve -input=false

echo "3/3 Checking for leftovers"
left=0

vpcs=$(aws ec2 describe-vpcs --region "$REGION" \
  --filters "Name=tag:Name,Values=$CLUSTER" --query 'Vpcs[].VpcId' --output text)
if [[ -n "$vpcs" ]]; then echo "  LEFTOVER VPC: $vpcs"; left=1; fi

nats=$(aws ec2 describe-nat-gateways --region "$REGION" \
  --filter "Name=tag:Cluster,Values=$CLUSTER" "Name=state,Values=available,pending" \
  --query 'NatGateways[].NatGatewayId' --output text)
if [[ -n "$nats" ]]; then echo "  LEFTOVER NAT gateway: $nats"; left=1; fi

vols=$(aws ec2 describe-volumes --region "$REGION" \
  --filters "Name=tag:kubernetes.io/cluster/$CLUSTER,Values=owned" \
  --query 'Volumes[].VolumeId' --output text)
if [[ -n "$vols" ]]; then echo "  LEFTOVER EBS volumes: $vols"; left=1; fi

lbs=$(aws elbv2 describe-load-balancers --region "$REGION" \
  --query "LoadBalancers[?contains(LoadBalancerName, '$CLUSTER')].LoadBalancerArn" --output text)
if [[ -n "$lbs" ]]; then echo "  LEFTOVER load balancers: $lbs"; left=1; fi

eips=$(aws ec2 describe-addresses --region "$REGION" \
  --filters "Name=tag:Cluster,Values=$CLUSTER" \
  --query 'Addresses[].AllocationId' --output text)
if [[ -n "$eips" ]]; then echo "  LEFTOVER Elastic IPs: $eips"; left=1; fi

if ((left == 0)); then
  echo "Clean. Nothing billable found for '$CLUSTER'."
else
  echo "Some resources are still there. Delete them in the console, or the bill keeps running."
  exit 2
fi
