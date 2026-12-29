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
  description = "Admin CLI profile, used for this stack only."
}
variable "admin_user" {
  type        = string
  description = "IAM user allowed to assume the lab roles."
}
variable "automation_role_arns" {
  type        = list(string)
  description = "Roles that may also use the deploy role: the workers of Jenkins (output worker_role_arn of infra/jenkins)."
  default     = []
}
variable "account_id" {
  type        = string
  description = "Pinned account. Terraform stops if the profile belongs to another one."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}
variable "alert_email" {
  type        = string
  description = "Receives the budget alarms."
  sensitive   = true
}
variable "monthly_cap_usd" {
  type    = number
  default = 150
}
