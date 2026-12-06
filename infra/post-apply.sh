#!/bin/bash
# Run once after terraform apply:
#  - app-secret (DATABASE_URL) for the pods
#  - a deploy-only kubeconfig for Jenkins, stored in S3. Jenkins can't use LabRole for kubectl:
#    EKS already registers LabRole as the node role, so it can't also get an admin access entry.
set -euo pipefail
cd "$(dirname "$0")"
CLUSTER=$(terraform output -raw cluster_name)
BUCKET=$(terraform output -raw bucket)
aws eks update-kubeconfig --name "$CLUSTER"

kubectl create secret generic app-secret \
  --from-literal=DATABASE_URL="$(terraform output -raw database_url)" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl create serviceaccount jenkins-deployer --dry-run=client -o yaml | kubectl apply -f -
kubectl create rolebinding jenkins-deployer --clusterrole=edit \
  --serviceaccount=default:jenkins-deployer --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f - <<'YAML'
apiVersion: v1
kind: Secret
metadata:
  name: jenkins-deployer-token
  annotations:
    kubernetes.io/service-account.name: jenkins-deployer
type: kubernetes.io/service-account-token
YAML
until TOKEN=$(kubectl get secret jenkins-deployer-token -o jsonpath='{.data.token}' | base64 -d) && [ -n "$TOKEN" ]; do sleep 2; done

ENDPOINT=$(aws eks describe-cluster --name "$CLUSTER" --query cluster.endpoint --output text)
CA=$(aws eks describe-cluster --name "$CLUSTER" --query cluster.certificateAuthority.data --output text)
KC=$(mktemp)
cat > "$KC" <<YAML
apiVersion: v1
kind: Config
clusters:
  - name: eks
    cluster: { server: $ENDPOINT, certificate-authority-data: $CA }
users:
  - name: jenkins-deployer
    user: { token: $TOKEN }
contexts:
  - name: eks
    context: { cluster: eks, user: jenkins-deployer, namespace: default }
current-context: eks
YAML
aws s3 cp --quiet "$KC" "s3://$BUCKET/ci/kubeconfig" && rm -f "$KC"
echo "Jenkins: $(terraform output -raw jenkins_url)  user: admin  password: $(terraform output -raw jenkins_password)"
