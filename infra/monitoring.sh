#!/bin/bash
# Installs Prometheus + Grafana (kube-prometheus-stack) into the "monitoring" namespace, plus our alerts and dashboard.
# Run after post-apply.sh. Grafana: http://<node IP>:30300 (admin / terraform output -raw grafana_password)
set -euo pipefail
cd "$(dirname "$0")"
M=../k8s/monitoring
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create secret generic grafana-admin --from-literal=admin-user=admin \
  --from-literal=admin-password="$(terraform output -raw grafana_password)" --dry-run=client -o yaml | kubectl apply -f -
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --version 94.4.2 -n monitoring -f $M/values.yaml --wait --timeout 10m
kubectl apply -f $M/alerts.yaml -f $M/dashboard.yaml
NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}')
echo "Grafana:    http://$NODE_IP:30300  (user admin, password: terraform output -raw grafana_password)"
echo "Prometheus: http://$NODE_IP:30090"
