variable "environment" {
  description = "Environment name (e.g., dev, prod)"
  type        = string
}

variable "resource_prefix" {
  description = "Prefix for resource naming"
  type        = string
}

variable "common_tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "kms_key_arn" {
  description = "KMS key ARN for encryption"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for Lambda deployment"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Lambda deployment"
  type        = list(string)
}

variable "allowed_file_extensions" {
  description = "Allowed file extensions for upload"
  type        = list(string)
  default     = [".csv", ".xlsx", ".xls"]
}

variable "max_file_size_mb" {
  description = "Maximum file size in MB"
  type        = number
  default     = 100
}