variable "name"            { type = string }
variable "environment"     { type = string }
variable "runtime"         { type = string }
variable "memory_mb"       { type = number; default = 256 }
variable "timeout_seconds" { type = number; default = 30 }
variable "vpc_enabled"     { type = bool; default = false }
variable "vpc_id"          { type = string; default = "" }
variable "subnet_ids"      { type = list(string); default = [] }
variable "issue_number"    { type = number }
variable "requested_by"    { type = string }
