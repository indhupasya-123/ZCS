locals {
  default_tags = {
    Project     = "ODOSS"
    Environment = var.environment
    Owner       = "ZionCloudSolutions"
    ManagedBy   = "Terraform"
    CostCenter  = "DevSecOps"
  }
}

