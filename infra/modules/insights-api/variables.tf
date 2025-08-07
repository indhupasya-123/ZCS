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
  description = "VPC ID for API Gateway VPC endpoint"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for VPC endpoint"
  type        = list(string)
}

variable "athena_workgroup_name" {
  description = "Name of the Athena workgroup"
  type        = string
}

variable "glue_catalog_database_name" {
  description = "Name of the Glue catalog database"
  type        = string
}

variable "lakehouse_bucket_arns" {
  description = "Map of data zone to bucket ARNs"
  type        = map(string)
}

variable "enable_quicksight" {
  description = "Enable QuickSight setup (requires manual configuration)"
  type        = bool
  default     = false
}

variable "enable_api_gateway" {
  description = "Enable API Gateway for data access"
  type        = bool
  default     = true
}

variable "api_gateway_config" {
  description = "Configuration for API Gateway"
  type = object({
    endpoint_type          = string
    throttle_burst_limit  = number
    throttle_rate_limit   = number
    enable_api_key        = bool
    enable_usage_plan     = bool
  })
  default = {
    endpoint_type         = "PRIVATE"
    throttle_burst_limit = 100
    throttle_rate_limit  = 50
    enable_api_key       = true
    enable_usage_plan    = true
  }
}

variable "jupyter_task_definition_arn" {
  description = "ARN of the existing Jupyter task definition"
  type        = string
  default     = ""
}

variable "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  type        = string
  default     = ""
}