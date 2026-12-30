variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ca-central-1"
}

variable "dr_region" {
  description = "AWS region to copy EBS snapshots to"
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Prefix used for resource names"
  type        = string
  default     = "immich"
}

variable "ami_id" {
  description = "ID of the Immich AMI to use for the EC2 instance"
  type        = string

  validation {
    condition     = can(regex("^ami-[0-9a-f]+$", var.ami_id))
    error_message = "The AMI ID must be a valid AWS AMI ID."
  }
}

variable "upload_location" {
  description = "Mount path for uploaded files"
  type        = string

  validation {
    condition     = startswith(var.upload_location, "/")
    error_message = "The upload location must be an absolute path."
  }
}

variable "db_data_location" {
  description = "Mount path for database data"
  type        = string

  validation {
    condition     = startswith(var.db_data_location, "/")
    error_message = "The database data location must be an absolute path."
  }
}

variable "db_password" {
  description = "Immich database password"
  type        = string
  sensitive   = true
}

variable "db_username" {
  description = "Immich database username"
  type        = string
  sensitive   = true
}

variable "db_database_name" {
  description = "Immich database name"
  type        = string
  sensitive   = true
}

# variable "database_url" {
#   description = "Database connection URL for the upload Lambda"
#   type        = string
#   sensitive   = true
# }

