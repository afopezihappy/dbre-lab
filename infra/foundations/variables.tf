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
variable "secret_recovery_days" {
  type        = number
  description = "0 while the secrets are empty, so the stack can be rebuilt. Set 7 once they hold values."
  default     = 0
}
variable "data_kms_key_arn" {
  type        = string
  description = "Output of the bootstrap stack."
}
variable "vpc_cidr" {
  type    = string
  default = "10.80.0.0/16"
}
variable "nat_enabled" {
  type        = bool
  description = "Turn on only while installing packages. Needs one free Elastic IP."
  default     = false
}
variable "endpoints_enabled" {
  type        = bool
  description = "Turn off to park the lab. Interface endpoints bill per hour."
  default     = true
}
variable "interface_endpoints" {
  type = set(string)
  # ec2messages is not needed: SSM Agent 3.3.40.0 and later uses ssmmessages instead.
  default = ["ssm", "ssmmessages", "secretsmanager"]
}
variable "secret_names" {
  type    = set(string)
  default = ["postgres-superuser", "postgres-replicator", "patroni-restapi", "app-migrator", "app-simulator", "monitor"]
}
