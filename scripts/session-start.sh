#!/bin/bash
# Run after "Start Lab" + pasting the new keys into the `lab` profile. Nothing is rebuilt:
# the stopped EC2s come back, then this fixes what changes per session (IPs, your IP, the Spot node).
set -euo pipefail
export AWS_PROFILE=lab AWS_REGION=us-east-1
cd "$(dirname "$0")/../infra"

aws sts get-caller-identity >/dev/null || { echo "Keys expired: paste the new AWS Details into ~/.aws/credentials [lab]"; exit 1; }

# the lab normally restarts them itself; this covers the case where it doesn't
STOPPED=$(aws ec2 describe-instances --filters Name=tag:Project,Values=transcoder Name=instance-state-name,Values=stopped \
  --query 'Reservations[].Instances[].InstanceId' --output text)
[ -n "$STOPPED" ] && aws ec2 start-instances --instance-ids $STOPPED >/dev/null && echo "started $STOPPED"

# new public IPs -> refresh state/outputs (refresh-only never changes resources), then let only your current IP in
MY_IP=$(curl -s https://checkip.amazonaws.com)/32
terraform apply -refresh-only -auto-approve -input=false -var admin_cidr="$MY_IP" >/dev/null
terraform apply -auto-approve -input=false -var admin_cidr="$MY_IP" \
  -target=aws_security_group.jenkins -target=aws_vpc_security_group_ingress_rule.monitoring >/dev/null
echo "firewall opened for $MY_IP"

aws eks update-kubeconfig --name "$(terraform output -raw cluster_name)" >/dev/null
node_ready() { kubectl get nodes --no-headers 2>/dev/null | grep -qw Ready; }
wait_node() { for _ in $(seq 1 "$1"); do node_ready && return 0; sleep 10; done; return 1; }
if ! wait_node 30; then
  # a Spot node coming back from a stopped lab sometimes never rejoins: terminate it, the node group launches a fresh one
  ASG=$(aws eks describe-nodegroup --cluster-name "$(terraform output -raw cluster_name)" --nodegroup-name main \
    --query 'nodegroup.resources.autoScalingGroups[0].name' --output text)
  OLD=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG" \
    --query 'AutoScalingGroups[0].Instances[].InstanceId' --output text)
  echo "node not Ready after 5 min, replacing $OLD"
  [ -n "$OLD" ] && aws ec2 terminate-instances --instance-ids $OLD >/dev/null
  wait_node 60 || { echo "still no Ready node after 10 more min"; exit 1; }
fi
# "available", not "rollout status": a rollout that waited too long for a node is marked as failed even once its pods run
kubectl wait --for=condition=available deploy/api deploy/worker deploy/frontend --timeout=300s >/dev/null

NODE=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}')
echo "App:        http://$NODE:30080"
echo "Grafana:    http://$NODE:30300  (admin / cd infra && terraform output -raw grafana_password)"
echo "Prometheus: http://$NODE:30090"
echo "Jenkins:    $(terraform output -raw jenkins_url)  (admin / terraform output -raw jenkins_password)"
