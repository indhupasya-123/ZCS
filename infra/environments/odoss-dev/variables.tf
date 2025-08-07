variable "project" {
  default = "odoss"
}

variable "env" {
  default = "dev"
}

variable "tags" {
  type = map(string)
  default = {
    Project     = "ODOSS"
    Environment = "dev"
    Owner       = "Zion Cloud Solutions"
  }
}

variable "environment" {
  description = "Environment name suffix (e.g., dev, prod)"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region to deploy resources into"
  type        = string
  default     = "us-gov-west-1"
}


