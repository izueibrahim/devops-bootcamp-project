# Bonus: Ansible without port 22.
# The controller reaches the targets through SSM Session Manager (community.aws.aws_ssm).
# Module files travel through this private bucket via short-lived presigned URLs.
resource "aws_s3_bucket" "ssm_transfer" {
  bucket        = "devops-bootcamp-ssm-${var.name}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "ssm_transfer" {
  bucket                  = aws_s3_bucket.ssm_transfer.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ssm_transfer" {
  bucket = aws_s3_bucket.ssm_transfer.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

# Transfer objects are temporary
resource "aws_s3_bucket_lifecycle_configuration" "ssm_transfer" {
  bucket = aws_s3_bucket.ssm_transfer.id
  rule {
    id     = "expire-transfers"
    status = "Enabled"
    filter {}
    expiration { days = 1 }
  }
}

# Controller: open SSM sessions to the two targets only, use the transfer bucket,
# and look up instance ids by private IP.
data "aws_iam_policy_document" "controller_ssm_ansible" {
  statement {
    sid     = "StartSessionOnTargets"
    actions = ["ssm:StartSession"]
    resources = [
      aws_instance.web.arn,
      aws_instance.monitoring.arn,
      "arn:aws:ssm:${var.region}::document/SSM-SessionManagerRunShell",
      "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:document/SSM-SessionManagerRunShell",
    ]
  }
  statement {
    sid       = "ManageOwnSessions"
    actions   = ["ssm:TerminateSession", "ssm:ResumeSession"]
    resources = ["arn:aws:ssm:*:${data.aws_caller_identity.current.account_id}:session/*"]
  }
  statement {
    sid       = "DescribeInstances"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }
  statement {
    sid       = "TransferBucketList"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.ssm_transfer.arn]
  }
  statement {
    sid       = "TransferBucketObjects"
    actions   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.ssm_transfer.arn}/*"]
  }
}

resource "aws_iam_role_policy" "controller_ssm_ansible" {
  name   = "ansible-over-ssm"
  role   = aws_iam_role.server["controller"].id
  policy = data.aws_iam_policy_document.controller_ssm_ansible.json
}

output "ssm_transfer_bucket" {
  value = aws_s3_bucket.ssm_transfer.bucket
}
