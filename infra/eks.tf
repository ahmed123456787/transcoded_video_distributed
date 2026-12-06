resource "aws_eks_cluster" "main" {
  name     = "transcoder"
  version  = "1.37"
  role_arn = data.aws_iam_role.lab.arn

  vpc_config {
    subnet_ids = aws_subnet.public[*].id
  }

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # never slip into extended support ($0.60/h instead of $0.10/h)
  upgrade_policy { support_type = "STANDARD" }
}

resource "aws_launch_template" "nodes" {
  name = "transcoder-nodes"

  # hop limit 2 lets pods reach the node's LabRole credentials (needed for S3)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 20 # minimum for the EKS AMI
      volume_type = "gp3"
    }
  }
}

# 1x t3.medium (2 vCPU, 4 GB, 17 pods): smallest node that fits system pods + api + frontend + FFmpeg workers
resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "main"
  node_role_arn   = data.aws_iam_role.lab.arn
  subnet_ids      = aws_subnet.public[*].id
  ami_type        = "AL2023_x86_64_STANDARD"
  instance_types  = ["t3.medium"]
  capacity_type   = var.node_capacity_type

  scaling_config {
    desired_size = 1
    min_size     = 1
    max_size     = 2
  }

  launch_template {
    id      = aws_launch_template.nodes.id
    version = aws_launch_template.nodes.latest_version
  }
}

# needed by the worker HPA
resource "aws_eks_addon" "metrics_server" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "metrics-server"
  depends_on   = [aws_eks_node_group.main]
}
