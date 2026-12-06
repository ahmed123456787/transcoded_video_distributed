locals { azs = ["us-east-1a", "us-east-1b"] }

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "transcoder" }
}

resource "aws_internet_gateway" "main" { vpc_id = aws_vpc.main.id }

# EKS nodes, load balancer and the data EC2 live here; public IPs instead of a NAT gateway (~$32/month saved)
resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.${count.index + 1}.0/24"
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true
  tags = {
    Name                               = "transcoder-public-${local.azs[count.index]}"
    "kubernetes.io/role/elb"           = "1"
    "kubernetes.io/cluster/transcoder" = "shared"
  }
}

# RDS only (a DB subnet group needs 2 AZs); no internet route
resource "aws_subnet" "private" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.${count.index + 11}.0/24"
  availability_zone = local.azs[count.index]
  tags              = { Name = "transcoder-private-${local.azs[count.index]}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" { vpc_id = aws_vpc.main.id }

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# free: S3 traffic from the nodes stays on the AWS network
resource "aws_vpc_endpoint" "s3" {
  vpc_id          = aws_vpc.main.id
  service_name    = "com.amazonaws.us-east-1.s3"
  route_table_ids = [aws_route_table.public.id]
}

# --- security groups: data services only accept traffic from the EKS nodes ---
locals { eks_nodes_sg = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id }

resource "aws_security_group" "data" {
  name   = "transcoder-data"
  vpc_id = aws_vpc.main.id
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_vpc_security_group_ingress_rule" "data" {
  for_each                     = { kafka = 9092, redis = 6379 }
  security_group_id            = aws_security_group.data.id
  referenced_security_group_id = local.eks_nodes_sg
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  count             = var.ssh_cidr == null ? 0 : 1
  security_group_id = aws_security_group.data.id
  cidr_ipv4         = var.ssh_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_security_group" "rds" {
  name   = "transcoder-rds"
  vpc_id = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "rds" {
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = local.eks_nodes_sg
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
