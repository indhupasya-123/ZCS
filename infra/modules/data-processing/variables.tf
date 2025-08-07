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
  description = "VPC ID for Glue connections"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Glue connections"
  type        = list(string)
}

variable "glue_catalog_database_name" {
  description = "Name of the Glue catalog database"
  type        = string
}

variable "glue_scripts_bucket" {
  description = "S3 bucket for Glue scripts"
  type        = string
}

variable "glue_temp_bucket" {
  description = "S3 bucket for Glue temporary files"
  type        = string
}

variable "lakehouse_bucket_arns" {
  description = "Map of data zone to bucket ARNs"
  type        = map(string)
}

variable "lakehouse_bucket_ids" {
  description = "Map of data zone to bucket IDs (names)"
  type        = map(string)
  default     = {}
}

variable "glue_job_config" {
  description = "Configuration for Glue ETL jobs"
  type = object({
    glue_version    = string
    python_version  = string
    worker_type     = string
    number_workers  = number
    max_retries     = number
    timeout         = number
  })
  default = {
    glue_version   = "4.0"
    python_version = "3"
    worker_type    = "G.1X"
    number_workers = 2
    max_retries    = 1
    timeout        = 2880
  }
}

variable "enable_xray" {
  description = "Enable AWS X-Ray tracing"
  type        = bool
  default     = true
}