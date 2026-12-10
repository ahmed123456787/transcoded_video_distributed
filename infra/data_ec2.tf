data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "random_password" "db" {
  length  = 24
  special = false
}

# t3.small (2 GB): smallest size that fits Kafka (heap capped at 512 MB) + Redis + Postgres
resource "aws_instance" "data" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public[0].id
  private_ip                  = "10.0.1.10"
  vpc_security_group_ids      = [aws_security_group.data.id]
  iam_instance_profile        = "LabInstanceProfile"
  key_name                    = "vockey"
  user_data                   = templatefile("${path.module}/data_ec2_init.sh.tftpl", { db_password = random_password.db.result })
  user_data_replace_on_change = true

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
  }

  tags = { Name = "transcoder-data" }
  # a newer Amazon Linux image must not replace (and wipe) a running server
  lifecycle { ignore_changes = [ami] }
}
