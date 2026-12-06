# Learner Lab denies s3:GetBucketObjectLockConfiguration, which the aws_s3_bucket resource
# always reads, so the bucket is created once with the CLI and only referenced here:
#   aws s3api create-bucket --bucket transcoder-videos-<account-id>
# It survives terraform destroy (storage costs cents); empty it with: aws s3 rm s3://<bucket> --recursive
locals { bucket = "transcoder-videos-${data.aws_caller_identity.me.account_id}" }

# the browser uploads straight to S3 with a presigned PUT
resource "aws_s3_bucket_cors_configuration" "videos" {
  bucket = local.bucket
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
