variable "vpc_cidr_block" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "environment" {
  description = "Deployment environment name"
  type        = string
}

variable "availability_zones" {
  description = "List of AZs to deploy resources"
  type        = list(string)
}

