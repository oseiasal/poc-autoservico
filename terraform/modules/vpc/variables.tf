variable "name"               { type = string }
variable "environment"        { type = string }
variable "cidr_block"         { type = string }
variable "availability_zones" { type = number; default = 2 }
variable "nat_gateway"        { type = string; default = "none" } # none | single | one-per-az
variable "issue_number"       { type = number }
variable "requested_by"       { type = string }
