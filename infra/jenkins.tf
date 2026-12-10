variable "admin_cidr" {
  description = "Your public IP as x.x.x.x/32; only it can open Jenkins on :8080"
  type        = string
}

resource "random_password" "jenkins" {
  length  = 20
  special = false
}

resource "aws_security_group" "jenkins" {
  name   = "transcoder-jenkins"
  vpc_id = aws_vpc.main.id

  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Jenkins runs in AWS so image builds/pushes use AWS bandwidth; ECR/S3 access via LabRole
resource "aws_instance" "jenkins" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.medium"
  subnet_id              = aws_subnet.public[1].id
  vpc_security_group_ids = [aws_security_group.jenkins.id]
  iam_instance_profile   = "LabInstanceProfile"
  key_name               = "vockey"
  user_data = templatefile("${path.module}/jenkins_init.sh.tftpl", {
    jenkins_password = random_password.jenkins.result
  })
  user_data_replace_on_change = true

  # hop limit 2: the Jenkins container reaches the instance's LabRole credentials
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_size = 30 # docker build cache
    volume_type = "gp3"
  }

  tags = { Name = "transcoder-jenkins" }
  # a newer Amazon Linux image must not replace (and wipe) a running server
  lifecycle { ignore_changes = [ami] }
}

output "jenkins_url" { value = "http://${aws_instance.jenkins.public_ip}:8080" }

output "jenkins_password" {
  value     = random_password.jenkins.result
  sensitive = true
}
