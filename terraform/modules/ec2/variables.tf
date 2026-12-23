variable "name"             { type = string }
variable "environment"      { type = string }
variable "instance_type"    { type = string }
variable "os"               { type = string }
variable "vpc_id"           { type = string }
variable "subnet_id"        { type = string }
variable "assign_public_ip" { type = bool; default = false }
variable "key_pair"         { type = string; default = "" }
variable "issue_number"     { type = number }
variable "requested_by"     { type = string }
