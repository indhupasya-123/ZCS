# S3 Lakehouse buckets for each data zone
resource "aws_s3_bucket" "lakehouse" {
  for_each = toset(var.data_zones)
  bucket   = "${var.resource_prefix}-lakehouse-${each.key}"
  
  tags = merge(var.common_tags, {
    Name               = "${var.resource_prefix}-lakehouse-${each.key}"
    DataZone          = title(each.key)
    Purpose           = "${title(each.key)} data storage"
    DataClassification = each.key == "raw" ? "Unprocessed" : each.key == "silver" ? "Cleaned" : "Analytics-Ready"
  })
}

# Enable versioning for all lakehouse buckets
resource "aws_s3_bucket_versioning" "lakehouse" {
  for_each = aws_s3_bucket.lakehouse
  bucket   = each.value.id
  
  versioning_configuration {
    status = "Enabled"
  }
}

# Server-side encryption for all lakehouse buckets
resource "aws_s3_bucket_server_side_encryption_configuration" "lakehouse" {
  for_each = aws_s3_bucket.lakehouse
  bucket   = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# Block public access for all lakehouse buckets
resource "aws_s3_bucket_public_access_block" "lakehouse" {
  for_each = aws_s3_bucket.lakehouse
  bucket   = each.value.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Lifecycle policies for data zones
resource "aws_s3_bucket_lifecycle_configuration" "lakehouse" {
  for_each = aws_s3_bucket.lakehouse
  bucket   = each.value.id

  rule {
    id     = "archive-old-data"
    status = "Enabled"

    filter {}

    transition {
      days          = each.key == "raw" ? 30 : each.key == "silver" ? 90 : 180
      storage_class = "STANDARD_IA"
    }

    transition {
      days          = each.key == "raw" ? 90 : each.key == "silver" ? 180 : 365
      storage_class = "GLACIER"
    }

    dynamic "expiration" {
      for_each = each.key == "raw" ? [1] : []
      content {
        days = 730  # 2 years for raw data
      }
    }
  }
}

# S3 bucket for Glue scripts and artifacts
resource "aws_s3_bucket" "glue_scripts" {
  bucket = "${var.resource_prefix}-glue-scripts"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-glue-scripts"
    Purpose = "Glue ETL scripts and artifacts"
  })
}

resource "aws_s3_bucket_versioning" "glue_scripts" {
  bucket = aws_s3_bucket.glue_scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "glue_scripts" {
  bucket = aws_s3_bucket.glue_scripts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# S3 bucket for Athena query results
resource "aws_s3_bucket" "athena_results" {
  bucket = "${var.resource_prefix}-athena-results"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-athena-results"
    Purpose = "Athena query results"
  })
}

resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    id     = "cleanup-query-results"
    status = "Enabled"

    filter {}

    expiration {
      days = 7  # Keep query results for 7 days
    }
  }
}

# Glue Data Catalog Database
resource "aws_glue_catalog_database" "odoss_catalog" {
  count = var.enable_data_catalog ? 1 : 0
  
  name         = "${var.resource_prefix}_benefits_catalog"
  description  = "ODOSS benefits eligibility data catalog"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}_benefits_catalog"
    Purpose = "Central data catalog for benefits data"
  })
}

# Lake Formation setup
resource "aws_lakeformation_data_lake_settings" "odoss_datalake" {
  count = var.enable_lake_formation ? 1 : 0
  
  admins = concat(
    var.lake_formation_admins,
    [aws_iam_role.datalake_admin_role.arn]
  )
  
  # Enable trusted resources list  
  trusted_resource_owners = [data.aws_caller_identity.current.account_id]
  
  # For GovCloud, we'll handle permissions separately through Lake Formation permissions resources
  # instead of using create_database_default_permissions or create_table_default_permissions
  # which may not be fully supported in GovCloud regions
}

# Data Lake Administrator Role
resource "aws_iam_role" "datalake_admin_role" {
  name = "${var.resource_prefix}-datalake-admin-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = [
            "lakeformation.amazonaws.com",
            "glue.amazonaws.com"
          ]
        }
      }
    ]
  })

  tags = var.common_tags
}

# Data Lake Administrator Policy
resource "aws_iam_role_policy" "datalake_admin_policy" {
  name = "datalake-admin-policy"
  role = aws_iam_role.datalake_admin_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:*"
        ]
        Resource = concat(
          [for bucket in aws_s3_bucket.lakehouse : bucket.arn],
          [for bucket in aws_s3_bucket.lakehouse : "${bucket.arn}/*"],
          [aws_s3_bucket.glue_scripts.arn],
          ["${aws_s3_bucket.glue_scripts.arn}/*"],
          [aws_s3_bucket.athena_results.arn],
          ["${aws_s3_bucket.athena_results.arn}/*"]
        )
      },
      {
        Effect = "Allow"
        Action = [
          "glue:*",
          "lakeformation:*"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:Encrypt",
          "kms:GenerateDataKey",
          "kms:CreateGrant"
        ]
        Resource = var.kms_key_arn
      }
    ]
  })
}

# Lake Formation Resource Registration for S3 buckets
resource "aws_lakeformation_resource" "lakehouse_buckets" {
  for_each = var.enable_lake_formation ? aws_s3_bucket.lakehouse : {}
  
  arn      = each.value.arn
  role_arn = aws_iam_role.datalake_admin_role.arn
}

# Lake Formation permissions for admin role to create catalog resources
resource "aws_lakeformation_permissions" "admin_catalog_permissions" {
  count = var.enable_lake_formation ? 1 : 0
  
  principal   = aws_iam_role.datalake_admin_role.arn
  permissions = ["CREATE_DATABASE", "CREATE_TABLE", "ALTER", "DROP", "DESCRIBE"]

  catalog_resource = true
}

# Lake Formation permissions for admin role on the database
resource "aws_lakeformation_permissions" "admin_database_permissions" {
  count = var.enable_lake_formation && var.enable_data_catalog ? 1 : 0
  
  principal   = aws_iam_role.datalake_admin_role.arn
  permissions = ["ALL"]

  database {
    name = aws_glue_catalog_database.odoss_catalog[0].name
  }
}

# Lake Formation permissions for data zones
resource "aws_lakeformation_permissions" "database_permissions" {
  count = var.enable_lake_formation && var.enable_data_catalog ? 1 : 0
  
  principal   = var.data_analyst_role_arn != "" ? var.data_analyst_role_arn : aws_iam_role.datalake_admin_role.arn
  permissions = ["SELECT", "DESCRIBE"]

  database {
    name = aws_glue_catalog_database.odoss_catalog[0].name
  }
}

# S3 Object Ownership Controls
resource "aws_s3_bucket_ownership_controls" "lakehouse" {
  for_each = aws_s3_bucket.lakehouse
  bucket   = each.value.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# CloudWatch Log Groups for Data Lake monitoring
resource "aws_cloudwatch_log_group" "datalake_logs" {
  name              = "/aws/datalake/${var.resource_prefix}"
  retention_in_days = 30

  tags = var.common_tags
}

# Data source for current account ID
data "aws_caller_identity" "current" {}