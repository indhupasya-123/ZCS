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

variable "data_zones" {
  description = "Data lake zones"
  type        = list(string)
  default     = ["raw", "silver", "gold"]
}

variable "lake_formation_admins" {
  description = "List of IAM ARNs for Lake Formation administrators"
  type        = list(string)
  default     = []
}

variable "data_analyst_role_arn" {
  description = "IAM role ARN for data analysts"
  type        = string
  default     = ""
}

variable "enable_lake_formation" {
  description = "Enable AWS Lake Formation for data governance"
  type        = bool
  default     = true
}

variable "enable_data_catalog" {
  description = "Enable AWS Glue Data Catalog"
  type        = bool
  default     = true
}