# Lakehouse Infrastructure Integration
# This file integrates all lakehouse modules with existing infrastructure

# Layer 1: Data Ingestion
module "data_ingestion" {
  source = "../../modules/data-ingestion"
  
  environment        = local.environment
  resource_prefix    = local.resource_prefix
  common_tags        = local.common_tags
  kms_key_arn       = aws_kms_key.odoss_kms.arn
  vpc_id            = data.aws_vpc.existing.id
  private_subnet_ids = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
}

# Layer 2: Lakehouse Storage
module "lakehouse_storage" {
  source = "../../modules/lakehouse-storage"
  
  environment           = local.environment
  resource_prefix       = local.resource_prefix
  common_tags          = local.common_tags
  kms_key_arn          = aws_kms_key.odoss_kms.arn
  lake_formation_admins = []  # Will be populated with actual admin ARNs
  enable_lake_formation = false
  enable_data_catalog  = true
}

# Layer 3: Data Processing
module "data_processing" {
  source = "../../modules/data-processing"
  
  environment                = local.environment
  resource_prefix           = local.resource_prefix
  common_tags              = local.common_tags
  kms_key_arn              = aws_kms_key.odoss_kms.arn
  vpc_id                   = data.aws_vpc.existing.id
  private_subnet_ids       = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  glue_catalog_database_name = module.lakehouse_storage.glue_catalog_database_name
  glue_scripts_bucket       = module.lakehouse_storage.glue_scripts_bucket_id
  glue_temp_bucket         = module.lakehouse_storage.glue_scripts_bucket_id
  lakehouse_bucket_arns    = module.lakehouse_storage.lakehouse_bucket_arns
  lakehouse_bucket_ids     = module.lakehouse_storage.lakehouse_bucket_ids
}

# Layer 4: Analytics
module "analytics" {
  source = "../../modules/analytics"
  
  environment                = local.environment
  resource_prefix           = local.resource_prefix
  common_tags              = local.common_tags
  kms_key_arn              = aws_kms_key.odoss_kms.arn
  athena_results_bucket    = module.lakehouse_storage.athena_results_bucket_id
  glue_catalog_database_name = module.lakehouse_storage.glue_catalog_database_name
  create_sample_queries     = true
}

# Layer 5: ML Platform
module "ml_platform" {
  source = "../../modules/ml-platform"
  
  environment          = local.environment
  resource_prefix      = local.resource_prefix
  common_tags         = local.common_tags
  kms_key_arn         = aws_kms_key.odoss_kms.arn
  vpc_id              = data.aws_vpc.existing.id
  private_subnet_ids  = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  lakehouse_bucket_arns = module.lakehouse_storage.lakehouse_bucket_arns
  enable_model_registry = true
  enable_feature_store = false  # Feature Store not available in GovCloud
}

# Layer 6: Insights API and Enhanced Analytics
module "insights_api" {
  source = "../../modules/insights-api"
  
  environment                = local.environment
  resource_prefix           = local.resource_prefix
  common_tags              = local.common_tags
  kms_key_arn              = aws_kms_key.odoss_kms.arn
  vpc_id                   = data.aws_vpc.existing.id
  private_subnet_ids       = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  athena_workgroup_name    = module.analytics.athena_workgroup_name
  glue_catalog_database_name = module.lakehouse_storage.glue_catalog_database_name
  lakehouse_bucket_arns    = module.lakehouse_storage.lakehouse_bucket_arns
  enable_api_gateway       = true
  enable_quicksight        = false  # Requires manual setup in GovCloud
  ecs_cluster_name         = module.ecs_cluster.ecs_cluster_name
  
  # Reuse existing Jupyter task definition if available
  jupyter_task_definition_arn = ""  # Will create new enhanced version
}

# Additional integrations with existing services

# Update existing Jupyter service IAM role to access lakehouse
resource "aws_iam_role_policy" "jupyter_lakehouse_access" {
  name = "jupyter-lakehouse-access"
  role = module.jupyter_service.task_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ]
        Resource = concat(
          values(module.lakehouse_storage.lakehouse_bucket_arns),
          [for arn in values(module.lakehouse_storage.lakehouse_bucket_arns) : "${arn}/*"],
          [
            module.ml_platform.ml_artifacts_bucket_arn,
            "${module.ml_platform.ml_artifacts_bucket_arn}/*"
          ]
        )
      },
      {
        Effect = "Allow"
        Action = [
          "athena:*"
        ]
        Resource = [
          module.analytics.athena_workgroup_arn,
          "arn:aws-us-gov:athena:*:*:datacatalog/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetPartition",
          "glue:GetPartitions"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "sagemaker:CreatePresignedDomainUrl",
          "sagemaker:ListUserProfiles",
          "sagemaker:DescribeUserProfile"
        ]
        Resource = [
          module.ml_platform.sagemaker_domain_arn,
          "${module.ml_platform.sagemaker_domain_arn}/*"
        ]
      }
    ]
  })
}

# VPC Endpoints for new services (if not already present)
resource "aws_vpc_endpoint" "glue" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.glue"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.resource_prefix}-glue-endpoint"
  })
}

resource "aws_vpc_endpoint" "athena" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.athena"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.resource_prefix}-athena-endpoint"
  })
}

resource "aws_vpc_endpoint" "sagemaker_api" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.sagemaker.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.resource_prefix}-sagemaker-api-endpoint"
  })
}

resource "aws_vpc_endpoint" "sagemaker_runtime" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.sagemaker.runtime"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.resource_prefix}-sagemaker-runtime-endpoint"
  })
}

# Outputs for easy access
output "lakehouse_summary" {
  description = "Summary of lakehouse infrastructure"
  value = {
    ingestion_bucket      = module.data_ingestion.ingestion_bucket_id
    lakehouse_buckets     = module.lakehouse_storage.lakehouse_bucket_ids
    glue_database        = module.lakehouse_storage.glue_catalog_database_name
    athena_workgroup     = module.analytics.athena_workgroup_name
    sagemaker_domain_url = module.ml_platform.sagemaker_domain_url
    api_gateway_url      = module.insights_api.api_gateway_invoke_url
    ml_artifacts_bucket  = module.ml_platform.ml_artifacts_bucket_id
  }
}

output "data_scientist_access" {
  description = "Access information for data scientists"
  value = {
    jupyter_notebook_url  = "http://${module.jupyter_service.alb_dns_name}"
    sagemaker_studio_url = module.ml_platform.sagemaker_domain_url
    athena_workgroup     = module.analytics.athena_workgroup_name
    api_endpoint         = module.insights_api.api_gateway_invoke_url
  }
}

output "api_access" {
  description = "API access information"
  value = {
    api_url    = module.insights_api.api_gateway_invoke_url
    api_key_id = module.insights_api.api_key_id
    usage_info = "Use x-api-key header with the API key value"
  }
  sensitive = true
}