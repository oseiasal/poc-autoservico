# Lê e decodifica o JSON do pedido
locals {
  order = jsondecode(file("${path.root}/../${var.order_file}"))
}

# Roteia para o módulo correto com base no tipo do pedido
module "ec2" {
  count  = local.order.type == "ec2" ? 1 : 0
  source = "./modules/ec2"

  name             = local.order.name
  environment      = local.order.environment
  instance_type    = local.order.instance_type
  os               = local.order.os
  vpc_id           = local.order.vpc_id
  subnet_id        = local.order.subnet_id
  assign_public_ip = try(local.order.assign_public_ip, false)
  key_pair         = try(local.order.key_pair, "")
  issue_number     = local.order.issue_number
  requested_by     = local.order.requested_by
}

module "vpc" {
  count  = local.order.type == "vpc" ? 1 : 0
  source = "./modules/vpc"

  name               = local.order.name
  environment        = local.order.environment
  cidr_block         = local.order.cidr_block
  availability_zones = local.order.availability_zones
  nat_gateway        = local.order.nat_gateway
  issue_number       = local.order.issue_number
  requested_by       = local.order.requested_by
}

module "subnet" {
  count  = local.order.type == "subnet" ? 1 : 0
  source = "./modules/subnet"

  name              = local.order.name
  environment       = local.order.environment
  vpc_id            = local.order.vpc_id
  cidr_block        = local.order.cidr_block
  availability_zone = local.order.availability_zone
  subnet_type       = local.order.subnet_type
  issue_number      = local.order.issue_number
  requested_by      = local.order.requested_by
}

module "lambda" {
  count  = local.order.type == "lambda" ? 1 : 0
  source = "./modules/lambda"

  name            = local.order.name
  environment     = local.order.environment
  runtime         = local.order.runtime
  memory_mb       = local.order.memory_mb
  timeout_seconds = local.order.timeout_seconds
  vpc_enabled     = try(local.order.vpc_enabled, false)
  vpc_id          = try(local.order.vpc_id, "")
  subnet_ids      = try(local.order.subnet_ids, [])
  issue_number    = local.order.issue_number
  requested_by    = local.order.requested_by
}

# Outputs unificados — cada módulo expõe o que criou
output "resource_type" {
  value = local.order.type
}

output "resource_name" {
  value = local.order.name
}

output "ec2" {
  value     = length(module.ec2) > 0 ? module.ec2[0] : null
  sensitive = false
}

output "vpc" {
  value = length(module.vpc) > 0 ? module.vpc[0] : null
}

output "subnet" {
  value = length(module.subnet) > 0 ? module.subnet[0] : null
}

output "lambda" {
  value = length(module.lambda) > 0 ? module.lambda[0] : null
}
