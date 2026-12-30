variable "ami_name" {
  description = "Name to assign to the generated AMI"
  type        = string
}

variable "aws_region" {
  description = "AWS region in which to build the AMI"
  type        = string
  default     = "ca-central-1"
}

variable "dr_region" {
  description = "Additional region to which the AMI is copied"
  type        = string
  default     = "eu-central-1"
}

variable "project_name" {
  description = "Project name used for AMI tags"
  type        = string
  default     = "immich"
}
