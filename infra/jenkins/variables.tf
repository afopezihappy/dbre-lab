variable "region" {
  type    = string
  default = "us-east-1"
}
variable "aws_profile" {
  type        = string
  description = "Admin CLI profile. Used only to create or change Jenkins."
}
variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}
variable "labs" {
  type        = list(string)
  description = "The labs that Jenkins may build and check. Add a name and apply again for a new lab."
}
variable "repo_url" {
  type        = string
  description = "Public git address of this repository. Jenkins takes all code from there."
}
variable "repo_branch" {
  type    = string
  default = "main"
}
variable "vpc_cidr" {
  type    = string
  default = "10.90.0.0/24"
}
variable "instance_type" {
  type    = string
  default = "t3.medium"
}
variable "worker_public_key_file" {
  type        = string
  description = "Written by jenkins/create.sh."
  default     = "../../.lab/jenkins/worker.pub"
}
