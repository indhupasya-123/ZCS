# S3 bucket for temporary Glue files
resource "aws_s3_bucket" "glue_temp" {
  bucket = "${var.resource_prefix}-glue-temp"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-glue-temp"
    Purpose = "Glue temporary files"
  })
}

resource "aws_s3_bucket_lifecycle_configuration" "glue_temp" {
  bucket = aws_s3_bucket.glue_temp.id

  rule {
    id     = "cleanup-temp-files"
    status = "Enabled"

    filter {}

    expiration {
      days = 1
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "glue_temp" {
  bucket = aws_s3_bucket.glue_temp.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# IAM Role for Glue ETL Jobs
resource "aws_iam_role" "glue_execution_role" {
  name = "${var.resource_prefix}-glue-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "glue.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

# Glue Service Policy
resource "aws_iam_role_policy_attachment" "glue_service_policy" {
  policy_arn = "arn:aws-us-gov:iam::aws:policy/service-role/AWSGlueServiceRole"
  role       = aws_iam_role.glue_execution_role.name
}

# Custom policy for Glue to access S3 and other resources
resource "aws_iam_role_policy" "glue_custom_policy" {
  name = "glue-custom-policy"
  role = aws_iam_role.glue_execution_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = concat(
          values(var.lakehouse_bucket_arns),
          [for arn in values(var.lakehouse_bucket_arns) : "${arn}/*"],
          [
            "arn:aws-us-gov:s3:::${var.glue_scripts_bucket}",
            "arn:aws-us-gov:s3:::${var.glue_scripts_bucket}/*",
            aws_s3_bucket.glue_temp.arn,
            "${aws_s3_bucket.glue_temp.arn}/*"
          ]
        )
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
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws-us-gov:logs:*:*:*"
      }
    ]
  })
}

# Security Group for Glue
resource "aws_security_group" "glue_sg" {
  name        = "${var.resource_prefix}-glue-sg"
  description = "Security group for Glue ETL jobs"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-glue-sg"
  })
}

# Glue Connection for VPC
resource "aws_glue_connection" "vpc_connection" {
  name = "${var.resource_prefix}-glue-vpc-connection"

  connection_properties = {
    JDBC_CONNECTION_URL = "jdbc:mysql://placeholder:3306/placeholder"
    USERNAME           = "placeholder"
    PASSWORD           = "placeholder"
  }

  physical_connection_requirements {
    availability_zone      = data.aws_subnet.first_private.availability_zone
    security_group_id_list = [aws_security_group.glue_sg.id]
    subnet_id              = data.aws_subnet.first_private.id
  }

  tags = var.common_tags
}

data "aws_subnet" "first_private" {
  id = var.private_subnet_ids[0]
}

# Main ETL Job for Benefits Data Processing
resource "aws_glue_job" "benefits_etl" {
  name         = "${var.resource_prefix}-benefits-etl"
  role_arn     = aws_iam_role.glue_execution_role.arn
  glue_version = var.glue_job_config.glue_version
  
  command {
    script_location = "s3://${var.glue_scripts_bucket}/etl/benefits_etl.py"
    python_version  = var.glue_job_config.python_version
  }
  
  default_arguments = {
    "--TempDir"                          = "s3://${aws_s3_bucket.glue_temp.bucket}/temp/"
    "--job-language"                     = "python"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-spark-ui"                  = "true"
    "--enable-metrics"                   = "true"
    "--enable-glue-datacatalog"         = "true"
    "--database-name"                    = var.glue_catalog_database_name
    "--raw-bucket"                       = lookup(var.lakehouse_bucket_arns, "raw", "")
    "--silver-bucket"                    = lookup(var.lakehouse_bucket_arns, "silver", "")
    "--gold-bucket"                      = lookup(var.lakehouse_bucket_arns, "gold", "")
  }

  worker_type     = var.glue_job_config.worker_type
  number_of_workers = var.glue_job_config.number_workers
  max_retries       = var.glue_job_config.max_retries
  timeout           = var.glue_job_config.timeout

  connections = [aws_glue_connection.vpc_connection.name]

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-benefits-etl"
    Purpose = "Main ETL job for benefits data processing"
  })
}

# Data Validation Job
resource "aws_glue_job" "data_validator" {
  name         = "${var.resource_prefix}-data-validator"
  role_arn     = aws_iam_role.glue_execution_role.arn
  glue_version = var.glue_job_config.glue_version
  
  command {
    script_location = "s3://${var.glue_scripts_bucket}/validation/data_validator.py"
    python_version  = var.glue_job_config.python_version
  }
  
  default_arguments = {
    "--TempDir"                          = "s3://${aws_s3_bucket.glue_temp.bucket}/temp/"
    "--job-language"                     = "python"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-metrics"                   = "true"
  }

  worker_type     = "G.1X"
  number_of_workers = 2
  max_retries       = 1
  timeout           = 60

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-data-validator"
    Purpose = "Data quality validation job"
  })
}

# Glue Crawlers for each data zone
resource "aws_glue_crawler" "lakehouse_crawler" {
  for_each = toset(["raw", "silver", "gold"])
  
  name          = "${var.resource_prefix}-${each.key}-crawler"
  role          = aws_iam_role.glue_crawler_role.arn
  database_name = var.glue_catalog_database_name

  s3_target {
    # Use bucket IDs if available, otherwise extract bucket name from ARN
    path = "s3://${lookup(var.lakehouse_bucket_ids, each.key, "") != "" ? lookup(var.lakehouse_bucket_ids, each.key, "") : replace(lookup(var.lakehouse_bucket_arns, each.key, ""), "/^arn:.*:s3:::/", "")}/"
  }
  
  schedule = each.key == "raw" ? "cron(0 * * * ? *)" : "cron(0 2 * * ? *)"  # Hourly for raw, daily for others

  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = {
        AddOrUpdateBehavior = "InheritFromTable"
      }
    }
  })

  tags = merge(var.common_tags, {
    Name     = "${var.resource_prefix}-${each.key}-crawler"
    DataZone = title(each.key)
  })
}

# IAM Role for Glue Crawlers
resource "aws_iam_role" "glue_crawler_role" {
  name = "${var.resource_prefix}-glue-crawler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "glue.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "glue_crawler_service_policy" {
  policy_arn = "arn:aws-us-gov:iam::aws:policy/service-role/AWSGlueServiceRole"
  role       = aws_iam_role.glue_crawler_role.name
}

resource "aws_iam_role_policy" "glue_crawler_s3_policy" {
  name = "glue-crawler-s3-policy"
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = concat(
          values(var.lakehouse_bucket_arns),
          [for arn in values(var.lakehouse_bucket_arns) : "${arn}/*"]
        )
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt"
        ]
        Resource = var.kms_key_arn
      }
    ]
  })
}

# Step Functions for workflow orchestration
resource "aws_iam_role" "step_functions_role" {
  name = "${var.resource_prefix}-step-functions-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "states.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy" "step_functions_policy" {
  name = "step-functions-policy"
  role = aws_iam_role.step_functions_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "glue:StartJobRun",
          "glue:GetJobRun",
          "glue:GetJobRuns",
          "glue:BatchStopJobRun"
        ]
        Resource = [
          aws_glue_job.benefits_etl.arn,
          aws_glue_job.data_validator.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords"
        ]
        Resource = "*"
      }
    ]
  })
}

# Step Functions State Machine for Data Pipeline
resource "aws_sfn_state_machine" "data_pipeline" {
  name     = "${var.resource_prefix}-data-pipeline"
  role_arn = aws_iam_role.step_functions_role.arn

  definition = jsonencode({
    Comment = "ODOSS Data Processing Pipeline"
    StartAt = "ValidateData"
    States = {
      ValidateData = {
        Type     = "Task"
        Resource = "arn:aws-us-gov:states:::glue:startJobRun.sync"
        Parameters = {
          JobName = aws_glue_job.data_validator.name
        }
        Next = "TransformData"
        Catch = [
          {
            ErrorEquals = ["States.ALL"]
            Next        = "NotifyFailure"
          }
        ]
      }
      TransformData = {
        Type     = "Task"
        Resource = "arn:aws-us-gov:states:::glue:startJobRun.sync"
        Parameters = {
          JobName = aws_glue_job.benefits_etl.name
        }
        Next = "CrawlData"
      }
      CrawlData = {
        Type = "Parallel"
        Branches = [
          {
            StartAt = "CrawlSilver"
            States = {
              CrawlSilver = {
                Type     = "Task"
                Resource = "arn:aws-us-gov:states:::aws-sdk:glue:startCrawler"
                Parameters = {
                  Name = aws_glue_crawler.lakehouse_crawler["silver"].name
                }
                End = true
              }
            }
          },
          {
            StartAt = "CrawlGold"
            States = {
              CrawlGold = {
                Type     = "Task"
                Resource = "arn:aws-us-gov:states:::aws-sdk:glue:startCrawler"
                Parameters = {
                  Name = aws_glue_crawler.lakehouse_crawler["gold"].name
                }
                End = true
              }
            }
          }
        ]
        Next = "NotifySuccess"
      }
      NotifySuccess = {
        Type = "Pass"
        Result = "Data pipeline completed successfully"
        End = true
      }
      NotifyFailure = {
        Type = "Fail"
        Error = "DataPipelineError"
        Cause = "Data validation or transformation failed"
      }
    }
  })

  tracing_configuration {
    enabled = var.enable_xray
  }

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-data-pipeline"
    Purpose = "Orchestrate data processing workflow"
  })
}

# CloudWatch Log Groups for monitoring
resource "aws_cloudwatch_log_group" "glue_logs" {
  name              = "/aws/glue/${var.resource_prefix}"
  retention_in_days = 7

  tags = var.common_tags
}