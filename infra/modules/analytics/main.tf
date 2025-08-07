# Athena Workgroup for optimized queries
resource "aws_athena_workgroup" "odoss_analytics" {
  name = "${var.resource_prefix}-analytics"
  
  configuration {
    result_configuration {
      output_location = "s3://${var.athena_results_bucket}/queries/"
      
      encryption_configuration {
        encryption_option = "SSE_KMS"
        kms_key_arn      = var.kms_key_arn
      }
    }
    
    enforce_workgroup_configuration    = var.athena_workgroup_config.enforce_workgroup_configuration
    publish_cloudwatch_metrics_enabled = var.athena_workgroup_config.publish_cloudwatch_metrics
    
    engine_version {
      selected_engine_version = "Athena engine version 3"
    }
    
    bytes_scanned_cutoff_per_query = var.athena_workgroup_config.bytes_scanned_cutoff_per_query
  }
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-analytics"
    Purpose = "Benefits eligibility analytics"
  })
}

# IAM Role for Athena queries
resource "aws_iam_role" "athena_execution_role" {
  name = "${var.resource_prefix}-athena-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "athena.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

# Policy for Athena to access S3 and Glue
resource "aws_iam_role_policy" "athena_policy" {
  name = "athena-query-policy"
  role = aws_iam_role.athena_execution_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:PutObject",
          "s3:GetBucketLocation"
        ]
        Resource = [
          "arn:aws-us-gov:s3:::${var.athena_results_bucket}",
          "arn:aws-us-gov:s3:::${var.athena_results_bucket}/*",
          "arn:aws-us-gov:s3:::${var.resource_prefix}-lakehouse-*",
          "arn:aws-us-gov:s3:::${var.resource_prefix}-lakehouse-*/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetTable",
          "glue:GetTables",
          "glue:GetPartition",
          "glue:GetPartitions",
          "glue:GetDatabases"
        ]
        Resource = [
          "arn:aws-us-gov:glue:*:*:catalog",
          "arn:aws-us-gov:glue:*:*:database/${var.glue_catalog_database_name}",
          "arn:aws-us-gov:glue:*:*:table/${var.glue_catalog_database_name}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = var.kms_key_arn
      }
    ]
  })
}

# Sample Athena Named Queries
resource "aws_athena_named_query" "eligibility_overlaps" {
  count       = var.create_sample_queries ? 1 : 0
  name        = "benefits_eligibility_overlaps"
  workgroup   = aws_athena_workgroup.odoss_analytics.id
  database    = var.glue_catalog_database_name
  description = "Find recipients eligible for multiple benefit programs"
  
  query = <<EOT
-- Find recipients eligible for multiple benefit programs
WITH eligible_recipients AS (
  SELECT 
    recipient_id,
    program_name,
    eligibility_status,
    processing_date
  FROM silver_benefits_data
  WHERE eligibility_status = 'ELIGIBLE'
    AND processing_date = current_date - interval '1' day
)
SELECT 
  recipient_id,
  COUNT(DISTINCT program_name) as program_count,
  ARRAY_AGG(program_name ORDER BY program_name) as eligible_programs,
  MAX(processing_date) as last_processed
FROM eligible_recipients
GROUP BY recipient_id 
HAVING COUNT(DISTINCT program_name) > 1
ORDER BY program_count DESC, recipient_id
LIMIT 1000;
EOT
}

resource "aws_athena_named_query" "program_statistics" {
  count       = var.create_sample_queries ? 1 : 0
  name        = "program_enrollment_statistics"
  workgroup   = aws_athena_workgroup.odoss_analytics.id
  database    = var.glue_catalog_database_name
  description = "Statistics for each benefit program"
  
  query = <<EOT
-- Program enrollment statistics with eligibility rates
WITH program_stats AS (
  SELECT 
    program_name,
    eligibility_status,
    COUNT(*) as recipient_count,
    AVG(data_quality_score) as avg_quality_score
  FROM silver_benefits_data
  WHERE processing_date >= current_date - interval '30' day
  GROUP BY program_name, eligibility_status
)
SELECT 
  program_name,
  SUM(CASE WHEN eligibility_status = 'ELIGIBLE' THEN recipient_count ELSE 0 END) as eligible_count,
  SUM(CASE WHEN eligibility_status = 'NOT_ELIGIBLE' THEN recipient_count ELSE 0 END) as not_eligible_count,
  SUM(recipient_count) as total_count,
  ROUND(100.0 * SUM(CASE WHEN eligibility_status = 'ELIGIBLE' THEN recipient_count ELSE 0 END) / SUM(recipient_count), 2) as eligibility_rate,
  ROUND(AVG(avg_quality_score), 3) as data_quality_score
FROM program_stats
GROUP BY program_name
ORDER BY total_count DESC;
EOT
}

resource "aws_athena_named_query" "data_quality_report" {
  count       = var.create_sample_queries ? 1 : 0
  name        = "data_quality_assessment"
  workgroup   = aws_athena_workgroup.odoss_analytics.id
  database    = var.glue_catalog_database_name
  description = "Data quality assessment across all programs"
  
  query = <<EOT
-- Data quality assessment report
SELECT 
  processing_date,
  program_name,
  COUNT(*) as total_records,
  SUM(CASE WHEN data_quality_score = 1.0 THEN 1 ELSE 0 END) as high_quality_records,
  SUM(CASE WHEN data_quality_score < 1.0 THEN 1 ELSE 0 END) as low_quality_records,
  ROUND(AVG(data_quality_score), 3) as avg_quality_score,
  ROUND(100.0 * SUM(CASE WHEN data_quality_score = 1.0 THEN 1 ELSE 0 END) / COUNT(*), 2) as quality_percentage
FROM silver_benefits_data
WHERE processing_date >= current_date - interval '7' day
GROUP BY processing_date, program_name
ORDER BY processing_date DESC, program_name;
EOT
}

resource "aws_athena_named_query" "cross_program_insights" {
  count       = var.create_sample_queries ? 1 : 0
  name        = "cross_program_eligibility_insights"
  workgroup   = aws_athena_workgroup.odoss_analytics.id
  database    = var.glue_catalog_database_name
  description = "Cross-program eligibility patterns"
  
  query = <<EOT
-- Analyze cross-program eligibility patterns
WITH program_pairs AS (
  SELECT 
    a.recipient_id,
    a.program_name as program_a,
    b.program_name as program_b
  FROM silver_benefits_data a
  JOIN silver_benefits_data b 
    ON a.recipient_id = b.recipient_id 
    AND a.program_name < b.program_name
  WHERE a.eligibility_status = 'ELIGIBLE'
    AND b.eligibility_status = 'ELIGIBLE'
    AND a.processing_date = b.processing_date
    AND a.processing_date = current_date - interval '1' day
)
SELECT 
  program_a,
  program_b,
  COUNT(DISTINCT recipient_id) as shared_recipients,
  ROUND(100.0 * COUNT(DISTINCT recipient_id) / 
    (SELECT COUNT(DISTINCT recipient_id) 
     FROM silver_benefits_data 
     WHERE program_name = program_a 
       AND eligibility_status = 'ELIGIBLE'
       AND processing_date = current_date - interval '1' day), 2) as overlap_percentage
FROM program_pairs
GROUP BY program_a, program_b
HAVING COUNT(DISTINCT recipient_id) > 10
ORDER BY shared_recipients DESC
LIMIT 50;
EOT
}

# CloudWatch dashboard for analytics monitoring
resource "aws_cloudwatch_dashboard" "analytics_dashboard" {
  dashboard_name = "${var.resource_prefix}-analytics-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Athena", "DataScannedInBytes", "WorkGroup", aws_athena_workgroup.odoss_analytics.name],
            [".", "TotalExecutionTimeInMillis", ".", "."],
            [".", "QueryQueueTimeInMillis", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = data.aws_region.current.name
          title   = "Athena Query Performance"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Athena", "EngineExecutionTimeInMillis", "WorkGroup", aws_athena_workgroup.odoss_analytics.name, { stat = "Average" }],
            ["...", { stat = "Maximum" }],
            ["...", { stat = "Minimum" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = data.aws_region.current.name
          title   = "Query Execution Time"
          period  = 300
        }
      }
    ]
  })
}

data "aws_region" "current" {}

# Create a data analyst user (example)
resource "aws_iam_user" "data_analyst" {
  name = "${var.resource_prefix}-data-analyst"
  path = "/analytics/"

  tags = merge(var.common_tags, {
    Purpose = "Data analyst user for Athena queries"
  })
}

resource "aws_iam_user_policy" "data_analyst_athena" {
  name = "athena-query-access"
  user = aws_iam_user.data_analyst.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:StopQueryExecution",
          "athena:GetWorkGroup",
          "athena:ListNamedQueries",
          "athena:GetNamedQuery"
        ]
        Resource = [
          aws_athena_workgroup.odoss_analytics.arn,
          "arn:aws-us-gov:athena:*:*:datacatalog/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:PutObject"
        ]
        Resource = [
          "arn:aws-us-gov:s3:::${var.athena_results_bucket}",
          "arn:aws-us-gov:s3:::${var.athena_results_bucket}/*"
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
        Resource = [
          "arn:aws-us-gov:glue:*:*:catalog",
          "arn:aws-us-gov:glue:*:*:database/${var.glue_catalog_database_name}",
          "arn:aws-us-gov:glue:*:*:table/${var.glue_catalog_database_name}/*"
        ]
      }
    ]
  })
}

# CloudWatch log group for Athena
resource "aws_cloudwatch_log_group" "athena_logs" {
  name              = "/aws/athena/${var.resource_prefix}"
  retention_in_days = 7

  tags = var.common_tags
}