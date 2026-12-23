# Bootstrap — rode UMA VEZ manualmente para criar o backend do Terraform e a Role OIDC.
# Após criar: copie os outputs para os GitHub Variables do repo.
#
# Uso:
#   cd terraform/bootstrap
#   terraform init
#   terraform apply -var="github_org=worker-tecnologia-criativa" -var="github_repo=poc-autoservico"

terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
}

variable "github_org"    { type = string }
variable "github_repo"   { type = string }
variable "aws_region"    { type = string; default = "us-east-1" }
variable "state_bucket"  { type = string; default = "" }
variable "lock_table"    { type = string; default = "" }

locals {
  prefix       = "autoservico"
  bucket_name  = var.state_bucket != "" ? var.state_bucket : "${local.prefix}-tfstate-${data.aws_caller_identity.current.account_id}"
  table_name   = var.lock_table != "" ? var.lock_table : "${local.prefix}-tflock"
}

data "aws_caller_identity" "current" {}

# S3 — estado do Terraform
resource "aws_s3_bucket" "tfstate" {
  bucket        = local.bucket_name
  force_destroy = false

  tags = { Name = local.bucket_name, ManagedBy = "terraform-bootstrap" }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# DynamoDB — lock do Terraform
resource "aws_dynamodb_table" "tflock" {
  name         = local.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  tags = { Name = local.table_name, ManagedBy = "terraform-bootstrap" }
}

# IAM Role para GitHub Actions via OIDC
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_org}/${var.github_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name               = "role-${local.prefix}-github-actions"
  assume_role_policy = data.aws_iam_policy_document.trust.json

  tags = { ManagedBy = "terraform-bootstrap" }
}

# Permissões mínimas para provisionar os recursos suportados
data "aws_iam_policy_document" "deploy" {
  # Terraform state
  statement {
    sid    = "TerraformState"
    effect = "Allow"
    actions = [
      "s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"
    ]
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*"
    ]
  }
  statement {
    sid    = "TerraformLock"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"
    ]
    resources = [aws_dynamodb_table.tflock.arn]
  }

  # EC2
  statement {
    sid    = "EC2Provision"
    effect = "Allow"
    actions = [
      "ec2:RunInstances", "ec2:TerminateInstances", "ec2:StopInstances", "ec2:StartInstances",
      "ec2:DescribeInstances", "ec2:DescribeInstanceStatus", "ec2:DescribeImages",
      "ec2:DescribeSubnets", "ec2:DescribeVpcs", "ec2:DescribeSecurityGroups",
      "ec2:DescribeKeyPairs", "ec2:DescribeAvailabilityZones",
      "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
      "ec2:CreateTags", "ec2:DeleteTags",
      "ec2:ModifyInstanceAttribute", "ec2:DescribeInstanceAttribute"
    ]
    resources = ["*"]
  }

  # VPC e Subnets
  statement {
    sid    = "VPCProvision"
    effect = "Allow"
    actions = [
      "ec2:CreateVpc", "ec2:DeleteVpc", "ec2:ModifyVpcAttribute", "ec2:DescribeVpcs",
      "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:ModifySubnetAttribute", "ec2:DescribeSubnets",
      "ec2:CreateInternetGateway", "ec2:DeleteInternetGateway",
      "ec2:AttachInternetGateway", "ec2:DetachInternetGateway",
      "ec2:DescribeInternetGateways",
      "ec2:CreateRouteTable", "ec2:DeleteRouteTable",
      "ec2:CreateRoute", "ec2:DeleteRoute",
      "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable",
      "ec2:DescribeRouteTables",
      "ec2:AllocateAddress", "ec2:ReleaseAddress", "ec2:DescribeAddresses",
      "ec2:CreateNatGateway", "ec2:DeleteNatGateway", "ec2:DescribeNatGateways"
    ]
    resources = ["*"]
  }

  # Lambda
  statement {
    sid    = "LambdaProvision"
    effect = "Allow"
    actions = [
      "lambda:CreateFunction", "lambda:DeleteFunction", "lambda:UpdateFunctionCode",
      "lambda:UpdateFunctionConfiguration", "lambda:GetFunction", "lambda:GetFunctionConfiguration",
      "lambda:ListFunctions", "lambda:AddPermission", "lambda:RemovePermission",
      "lambda:CreateEventSourceMapping", "lambda:DeleteEventSourceMapping",
      "lambda:TagResource", "lambda:UntagResource"
    ]
    resources = ["*"]
  }

  # IAM (somente para criar roles de Lambda)
  statement {
    sid    = "IAMLambdaRoles"
    effect = "Allow"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:AttachRolePolicy", "iam:DetachRolePolicy",
      "iam:GetRole", "iam:PassRole", "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies", "iam:TagRole", "iam:UntagRole"
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/role-lambda-*"]
  }

  # CloudWatch Logs
  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup", "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy", "logs:DescribeLogGroups",
      "logs:ListTagsLogGroup", "logs:TagLogGroup", "logs:UntagLogGroup"
    ]
    resources = ["arn:aws:logs:*:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/*"]
  }
}

resource "aws_iam_policy" "deploy" {
  name   = "policy-${local.prefix}-deploy"
  policy = data.aws_iam_policy_document.deploy.json
  tags   = { ManagedBy = "terraform-bootstrap" }
}

resource "aws_iam_role_policy_attachment" "deploy" {
  role       = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.deploy.arn
}

output "tf_state_bucket"     { value = aws_s3_bucket.tfstate.id }
output "tf_lock_table"       { value = aws_dynamodb_table.tflock.id }
output "github_actions_role" { value = aws_iam_role.github_actions.arn }
output "next_steps" {
  value = <<-EOT
    Configure as seguintes GitHub Variables no repo (Settings > Secrets and variables > Actions > Variables):
      AWS_DEPLOY_ROLE_ARN = ${aws_iam_role.github_actions.arn}
      TF_STATE_BUCKET     = ${aws_s3_bucket.tfstate.id}
      TF_LOCK_TABLE       = ${aws_dynamodb_table.tflock.id}
  EOT
}
