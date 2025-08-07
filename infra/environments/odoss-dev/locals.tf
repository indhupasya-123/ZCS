locals {
  account_id         = data.aws_caller_identity.current.account_id
  partition          = data.aws_partition.current.partition
  region             = var.aws_region
  environment_suffix = lower(var.environment)
  name_prefix        = "odoss-${local.environment_suffix}"
  resource_prefix    = "odoss-${local.environment_suffix}"
  environment        = var.environment
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  public_subnet_ids  = module.networking.public_subnet_ids
  common_tags = {
    Project     = "ODOSS"
    Environment = var.environment
    Owner       = "Zion Cloud Solutions"
  }
  tags = local.common_tags
}

