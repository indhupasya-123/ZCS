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

variable "athena_results_bucket" {
  description = "S3 bucket for Athena query results"
  type        = string
}

variable "glue_catalog_database_name" {
  description = "Name of the Glue catalog database"
  type        = string
}

variable "athena_workgroup_config" {
  description = "Configuration for Athena workgroup"
  type = object({
    enforce_workgroup_configuration    = bool
    publish_cloudwatch_metrics        = bool
    result_configuration_kms_key     = string
    bytes_scanned_cutoff_per_query   = number
    requester_pays_enabled           = bool
  })
  default = {
    enforce_workgroup_configuration   = true
    publish_cloudwatch_metrics       = true
    result_configuration_kms_key     = ""
    bytes_scanned_cutoff_per_query   = 10737418240  # 10 GB
    requester_pays_enabled           = false
  }
}

variable "create_sample_queries" {
  description = "Create sample Athena queries"
  type        = bool
  default     = true
}