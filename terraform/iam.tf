data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

locals {
  roles = {
    web        = "devops-web-role"
    controller = "devops-controller-role"
    monitoring = "devops-monitoring-role"
  }
}

# One role + instance profile per server (least privilege per server)
resource "aws_iam_role" "server" {
  for_each           = local.roles
  name               = each.value
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# SSM on all three servers: the only way into the private servers
resource "aws_iam_role_policy_attachment" "ssm" {
  for_each   = local.roles
  role       = aws_iam_role.server[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "server" {
  for_each = local.roles
  name     = "${each.value}-profile"
  role     = aws_iam_role.server[each.key].name
}

# Web server: pull-only access to its own ECR repository
data "aws_iam_policy_document" "web_ecr_pull" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "web_ecr_pull" {
  name   = "ecr-pull-app"
  role   = aws_iam_role.server["web"].id
  policy = data.aws_iam_policy_document.web_ecr_pull.json
}

# Controller: read its SSH key + secrets from Parameter Store
data "aws_iam_policy_document" "controller_params" {
  statement {
    actions   = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = ["arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter/devops/*"]
  }
  statement {
    actions   = ["kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "controller_params" {
  name   = "read-devops-parameters"
  role   = aws_iam_role.server["controller"].id
  policy = data.aws_iam_policy_document.controller_params.json
}

data "aws_caller_identity" "current" {}
