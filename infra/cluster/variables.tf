variable "project" {
  type        = string
  description = "Name of the lab, used in every AWS name and tag. Two labs need two names."
  default     = "dbre-lab"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,14}$", var.project))
    error_message = "project: 3 to 15 small letters, digits or dashes."
  }
}
variable "region" {
  type    = string
  default = "us-east-1"
}
variable "aws_profile" {
  type        = string
  description = "CLI profile that is allowed to assume the deploy role."
}
variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}
variable "deploy_role_arn" {
  type        = string
  description = "Output of the bootstrap stack. Required, so this stack can never run as admin."
  validation {
    condition     = endswith(var.deploy_role_arn, ":role/${var.project}-deploy")
    error_message = "deploy_role_arn must be the deploy role of this lab."
  }
}
variable "data_kms_key_arn" {
  type        = string
  description = "Output of the bootstrap stack. Encrypts every disk."
}
variable "state_bucket" {
  type        = string
  description = "Output of the bootstrap stack. Used to read the network."
}
variable "ssh_public_key_file" {
  type        = string
  description = "Public half of the lab SSH key. The private half stays on the Mac."
}
variable "ami_id" {
  type        = string
  description = "CentOS Stream 9 x86_64 20261215. Pinned, so a rebuild gives the same servers."
  default     = "ami-024e9296ac545c797"
}
variable "db_instance_type" {
  type    = string
  default = "t3.medium"
}
variable "etcd_instance_type" {
  type    = string
  default = "t3.micro"
}
variable "data_gb" {
  type    = number
  default = 30
}
variable "wal_gb" {
  type    = number
  default = 10
}
variable "load_balancer_enabled" {
  type        = bool
  description = "Turn off to park the lab. The load balancer bills per hour."
  default     = true
}
variable "ops_instance_type" {
  type    = string
  default = "t3.micro"
}
variable "ops_enabled" {
  type        = bool
  description = "Operations server ops1."
  default     = true
}
variable "rds_enabled" {
  type        = bool
  description = "RDS PostgreSQL, the publisher."
  default     = true
}
variable "proxy_enabled" {
  type        = bool
  description = "RDS Proxy. It bills per hour even when nobody uses it."
  default     = true
}
variable "rds_proxy_role_arn" {
  type        = string
  description = "Output of the bootstrap stack. Lets RDS Proxy log in as the application user."
}
variable "mon_instance_type" {
  type    = string
  default = "t3.small"
}
variable "mon_enabled" {
  type        = bool
  description = "Monitoring server mon1."
  default     = true
}
variable "alert_email" {
  type        = string
  description = "Gets the alerts, after confirming the mail from AWS."
}
