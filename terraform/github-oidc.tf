# Bonus: GitHub Actions builds the image and pushes it to ECR.
# Keyless: GitHub's OIDC token is exchanged for a short-lived role session.
# GitHub "immutable subject" format: owner@owner_id/repo@repo_id
# (see: gh api repos/<owner>/<repo>/actions/oidc/customization/sub)
variable "github_sub_prefix" {
  type    = string
  default = "repo:izueibrahim@94891645/devops-bootcamp-project@1495804303"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Only the main branch of this repo (build job) or its `production`
    # environment (deploy job) may assume the role. The `production` environment
    # has a deployment branch policy that allows `main` only, so both subjects
    # are bound to main.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "${var.github_sub_prefix}:ref:refs/heads/main",
        "${var.github_sub_prefix}:environment:production",
      ]
    }
  }
}

resource "aws_iam_role" "github_ecr_push" {
  name               = "devops-github-ecr-push"
  assume_role_policy = data.aws_iam_policy_document.github_assume.json
}

data "aws_iam_policy_document" "github_ecr_push" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "github_ecr_push" {
  name   = "ecr-push-app"
  role   = aws_iam_role.github_ecr_push.id
  policy = data.aws_iam_policy_document.github_ecr_push.json
}

output "github_actions_role_arn" {
  value = aws_iam_role.github_ecr_push.arn
}

# ---------- Bonus: CI deploys the new image to the web server ----------
# The push role may run ONE thing: AWS-RunShellScript on the Ansible controller,
# which then runs the playbook over SSM (CI never talks to the web server directly).
data "aws_iam_policy_document" "github_deploy" {
  statement {
    sid     = "RunPlaybookOnController"
    actions = ["ssm:SendCommand"]
    resources = [
      aws_instance.controller.arn,
      "arn:aws:ssm:${var.region}::document/AWS-RunShellScript",
    ]
  }
  statement {
    sid       = "ReadCommandResults"
    actions   = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_deploy" {
  name   = "deploy-via-controller"
  role   = aws_iam_role.github_ecr_push.id
  policy = data.aws_iam_policy_document.github_deploy.json
}

# ---------- Bonus: terraform plan gate on pull requests ----------
data "aws_iam_policy_document" "github_plan_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      # Only jobs in the `terraform-plan` environment, which requires the owner's
      # approval before a PR run may start (PR code can read state + secrets).
      values = ["${var.github_sub_prefix}:environment:terraform-plan"]
    }
  }
}

resource "aws_iam_role" "github_tf_plan" {
  name               = "devops-github-tf-plan"
  assume_role_policy = data.aws_iam_policy_document.github_plan_assume.json
}

# Read everything, change nothing...
resource "aws_iam_role_policy_attachment" "github_tf_plan_readonly" {
  role       = aws_iam_role.github_tf_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# ...except the state lock file, which plan writes and removes.
# Note: ReadOnlyAccess can read every SecureString in the account; that is why
# each PR plan run needs the owner's approval (environment `terraform-plan`).
data "aws_iam_policy_document" "github_tf_plan_state" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::devops-bootcamp-terraform-${var.name}"]
  }
  # State: read only
  statement {
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::devops-bootcamp-terraform-${var.name}/final-project/terraform.tfstate"]
  }
  # Lock file: the only object plan may create/remove
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::devops-bootcamp-terraform-${var.name}/final-project/terraform.tfstate.tflock"]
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

resource "aws_iam_role_policy" "github_tf_plan_state" {
  name   = "tf-state-lock"
  role   = aws_iam_role.github_tf_plan.id
  policy = data.aws_iam_policy_document.github_tf_plan_state.json
}

output "github_plan_role_arn" {
  value = aws_iam_role.github_tf_plan.arn
}
