locals {
  function_name = "${var.name}-${var.environment}"

  # Código placeholder inline para a função
  placeholder_code = <<-PYTHON
    def handler(event, context):
        return {"statusCode": 200, "body": "placeholder — faça deploy do código real via pipeline"}
  PYTHON
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = "role-lambda-${local.function_name}"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = {
    Name        = local.function_name
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}

resource "aws_iam_role_policy_attachment" "basic" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy_attachment" "vpc" {
  count      = var.vpc_enabled ? 1 : 0
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# Security Group (somente se VPC habilitada)
resource "aws_security_group" "this" {
  count       = var.vpc_enabled ? 1 : 0
  name        = "sg-lambda-${local.function_name}"
  description = "SG para Lambda ${local.function_name}"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Saida irrestrita"
  }

  tags = {
    Name        = "sg-lambda-${local.function_name}"
    Environment = var.environment
  }
}

# Zip do código placeholder
data "archive_file" "placeholder" {
  type        = "zip"
  output_path = "/tmp/placeholder_${local.function_name}.zip"

  source {
    content  = local.placeholder_code
    filename = "handler.py"
  }
}

resource "aws_lambda_function" "this" {
  function_name = local.function_name
  role          = aws_iam_role.this.arn
  handler       = "handler.handler"
  runtime       = var.runtime
  memory_size   = var.memory_mb
  timeout       = var.timeout_seconds
  filename      = data.archive_file.placeholder.output_path
  source_code_hash = data.archive_file.placeholder.output_base64sha256

  dynamic "vpc_config" {
    for_each = var.vpc_enabled ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = [aws_security_group.this[0].id]
    }
  }

  tags = {
    Name        = local.function_name
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}

resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = 30

  tags = {
    Environment = var.environment
  }
}
