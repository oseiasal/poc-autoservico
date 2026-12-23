locals {
  azs = slice(data.aws_availability_zones.available.names, 0, var.availability_zones)

  # Divide o CIDR em subnets /24 automaticamente
  # Ex: 10.10.0.0/16 → pub-a=10.10.0.0/24, pub-b=10.10.1.0/24, priv-a=10.10.10.0/24, priv-b=10.10.11.0/24
  public_subnets  = [for i, az in local.azs : cidrsubnet(var.cidr_block, 8, i)]
  private_subnets = [for i, az in local.azs : cidrsubnet(var.cidr_block, 8, i + 10)]

  common_tags = {
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# VPC
resource "aws_vpc" "this" {
  cidr_block           = var.cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, { Name = "vpc-${var.name}" })
}

# Internet Gateway
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(local.common_tags, { Name = "igw-${var.name}" })
}

# Subnets públicas
resource "aws_subnet" "public" {
  count             = length(local.azs)
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.public_subnets[count.index]
  availability_zone = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "subnet-${var.name}-pub-${substr(local.azs[count.index], -1, 1)}"
    Tier = "public"
  })
}

# Subnets privadas
resource "aws_subnet" "private" {
  count             = length(local.azs)
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.private_subnets[count.index]
  availability_zone = local.azs[count.index]

  tags = merge(local.common_tags, {
    Name = "subnet-${var.name}-priv-${substr(local.azs[count.index], -1, 1)}"
    Tier = "private"
  })
}

# Route table pública
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(local.common_tags, { Name = "rtb-${var.name}-pub" })
}

resource "aws_route_table_association" "public" {
  count          = length(aws_subnet.public)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# EIP + NAT Gateway (opcional)
resource "aws_eip" "nat" {
  count  = var.nat_gateway == "none" ? 0 : (var.nat_gateway == "single" ? 1 : length(local.azs))
  domain = "vpc"
  tags   = merge(local.common_tags, { Name = "eip-nat-${var.name}-${count.index}" })
}

resource "aws_nat_gateway" "this" {
  count         = length(aws_eip.nat)
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = merge(local.common_tags, { Name = "nat-${var.name}-${count.index}" })
  depends_on    = [aws_internet_gateway.this]
}

# Route table privada (aponta para o NAT)
resource "aws_route_table" "private" {
  count  = length(local.azs)
  vpc_id = aws_vpc.this.id

  dynamic "route" {
    for_each = length(aws_nat_gateway.this) > 0 ? [1] : []
    content {
      cidr_block     = "0.0.0.0/0"
      nat_gateway_id = var.nat_gateway == "one-per-az" ? aws_nat_gateway.this[count.index].id : aws_nat_gateway.this[0].id
    }
  }

  tags = merge(local.common_tags, {
    Name = "rtb-${var.name}-priv-${substr(local.azs[count.index], -1, 1)}"
  })
}

resource "aws_route_table_association" "private" {
  count          = length(aws_subnet.private)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}
