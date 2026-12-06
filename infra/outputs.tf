output "cluster_name" { value = aws_eks_cluster.main.name }
output "bucket" { value = aws_s3_bucket.videos.bucket }
output "ecr_backend" { value = aws_ecr_repository.app["transcoder-backend"].repository_url }
output "ecr_frontend" { value = aws_ecr_repository.app["transcoder-frontend"].repository_url }
output "data_ec2_private_ip" { value = aws_instance.data.private_ip }

output "database_url" {
  value     = "postgresql+psycopg2://${aws_db_instance.main.username}:${random_password.db.result}@${aws_db_instance.main.address}:5432/${aws_db_instance.main.db_name}"
  sensitive = true
}
