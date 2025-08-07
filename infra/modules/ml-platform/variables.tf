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
  description = "VPC ID for SageMaker domain"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for SageMaker domain"
  type        = list(string)
}

variable "lakehouse_bucket_arns" {
  description = "Map of data zone to bucket ARNs"
  type        = map(string)
}

variable "sagemaker_domain_config" {
  description = "Configuration for SageMaker domain"
  type = object({
    auth_mode                    = string
    default_instance_type        = string
    default_kernel_gateway_instance_type = string
    default_jupyter_instance_type = string
  })
  default = {
    auth_mode                    = "IAM"
    default_instance_type        = "ml.t3.large"
    default_kernel_gateway_instance_type = "ml.t3.large"
    default_jupyter_instance_type = "system"
  }
  # Note: In GovCloud, JupyterServer only supports "system" instance type.
  # The module has been hardcoded to use "system" for JupyterServer regardless of this configuration.
}

variable "enable_model_registry" {
  description = "Enable SageMaker model registry"
  type        = bool
  default     = true
}

variable "enable_feature_store" {
  description = "Enable SageMaker feature store"
  type        = bool
  default     = true
}

variable "data_scientist_users" {
  description = "List of data scientist user ARNs"
  type        = list(string)
  default     = []
}