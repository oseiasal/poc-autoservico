variable "name"              { type = string }
variable "environment"       { type = string }
variable "vpc_id"            { type = string }
variable "cidr_block"        { type = string }
variable "availability_zone" { type = string }
variable "subnet_type"       { type = string; default = "private" }
variable "issue_number"      { type = number }
variable "requested_by"      { type = string }
