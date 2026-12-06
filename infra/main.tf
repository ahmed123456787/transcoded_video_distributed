terraform {
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.0" }
    random = { source = "hashicorp/random", version = "~> 3.6" }
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags { tags = { Project = "transcoder" } }
}

# Learner Lab: IAM roles can't be created, everything uses the existing LabRole
data "aws_iam_role" "lab" { name = "LabRole" }
data "aws_caller_identity" "me" {}

variable "node_capacity_type" {
  description = "ON_DEMAND, or SPOT (~70% cheaper, nodes can be reclaimed; Kafka redelivers lost chunks)"
  default     = "ON_DEMAND"
}

variable "ssh_cidr" {
  description = "Your IP as x.x.x.x/32 to allow SSH (key: vockey) to the data EC2; null = no SSH"
  default     = null
}
