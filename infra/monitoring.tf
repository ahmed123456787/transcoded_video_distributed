# Prometheus + Grafana run in the cluster (infra/monitoring.sh installs them with Helm).
# Only your IP can open them, like Jenkins.
resource "random_password" "grafana" {
  length  = 20
  special = false
}

resource "aws_vpc_security_group_ingress_rule" "monitoring" {
  for_each          = { grafana = 30300, prometheus = 30090 }
  security_group_id = local.eks_nodes_sg
  cidr_ipv4         = var.admin_cidr
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

output "grafana_password" {
  value     = random_password.grafana.result
  sensitive = true
}
