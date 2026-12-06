resource "aws_s3_bucket" "videos" {
  bucket        = "transcoder-videos-${data.aws_caller_identity.me.account_id}"
  force_destroy = true # lets terraform destroy remove it even with videos inside
}

# the browser uploads straight to S3 with a presigned PUT
resource "aws_s3_bucket_cors_configuration" "videos" {
  bucket = aws_s3_bucket.videos.id
  cors_rule {
    allowed_methods = ["PUT", "GET"]
    allowed_origins = ["*"]
    allowed_headers = ["*"]
    max_age_seconds = 3000
  }
}

resource "aws_ecr_repository" "app" {
  for_each     = toset(["transcoder-backend", "transcoder-frontend"])
  name         = each.key
  force_delete = true
}
