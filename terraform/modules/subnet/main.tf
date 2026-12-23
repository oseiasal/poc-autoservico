resource "aws_subnet" "this" {
  vpc_id                  = var.vpc_id
  cidr_block              = var.cidr_block
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = var.subnet_type == "public"

  tags = {
    Name        = var.name
    Tier        = var.subnet_type
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}
