# Comprehensive Monitoring and Observability for ODOSS Data Platform

# CloudWatch Dashboard for entire data platform
resource "aws_cloudwatch_dashboard" "odoss_platform_dashboard" {
  dashboard_name = "${local.resource_prefix}-platform-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      # Data Ingestion Metrics
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", module.data_ingestion.lambda_function_name],
            [".", "Errors", ".", "."],
            [".", "Duration", ".", ".", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = local.region
          title   = "Data Ingestion Lambda Performance"
          period  = 300
        }
      },
      # S3 Storage Metrics
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/S3", "BucketSizeBytes", "BucketName", module.lakehouse_storage.lakehouse_bucket_ids.raw, "StorageType", "StandardStorage", { stat = "Average" }],
            ["...", module.lakehouse_storage.lakehouse_bucket_ids.silver, ".", ".", { stat = "Average" }],
            ["...", module.lakehouse_storage.lakehouse_bucket_ids.gold, ".", ".", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = true
          region  = local.region
          title   = "Lakehouse Storage Usage"
          period  = 86400
          yAxis = {
            left = {
              label = "Bytes"
            }
          }
        }
      },
      # Glue ETL Metrics
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Glue", "glue.driver.aggregate.recordsRead", "JobName", module.data_processing.benefits_etl_job_name, "JobRunId", "ALL", { stat = "Sum" }],
            [".", "glue.driver.aggregate.recordsWritten", ".", ".", ".", ".", { stat = "Sum" }],
            [".", "glue.driver.aggregate.bytesRead", ".", ".", ".", ".", { stat = "Sum" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = local.region
          title   = "Glue ETL Processing Metrics"
          period  = 300
        }
      },
      # Athena Query Performance
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Athena", "DataScannedInBytes", "WorkGroup", module.analytics.athena_workgroup_name, { stat = "Sum" }],
            [".", "TotalExecutionTimeInMillis", ".", ".", { stat = "Average" }],
            [".", "QueryQueueTimeInMillis", ".", ".", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = local.region
          title   = "Athena Analytics Performance"
          period  = 300
        }
      },
      # Step Functions Workflow
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/States", "ExecutionsSucceeded", "StateMachineArn", module.data_processing.step_functions_state_machine_arn, { stat = "Sum" }],
            [".", "ExecutionsFailed", ".", ".", { stat = "Sum" }],
            [".", "ExecutionTime", ".", ".", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = local.region
          title   = "Data Pipeline Workflow Status"
          period  = 300
        }
      },
      # API Gateway Metrics
      {
        type   = "metric"
        x      = 12
        y      = 12
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/ApiGateway", "Count", "ApiName", "${local.resource_prefix}-data-api", { stat = "Sum" }],
            [".", "4XXError", ".", ".", { stat = "Sum" }],
            [".", "5XXError", ".", ".", { stat = "Sum" }],
            [".", "Latency", ".", ".", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = local.region
          title   = "API Gateway Performance"
          period  = 300
        }
      }
    ]
  })
}

# CloudWatch Alarms for critical metrics

# Data Ingestion Lambda Errors
resource "aws_cloudwatch_metric_alarm" "ingestion_lambda_errors" {
  alarm_name          = "${local.resource_prefix}-ingestion-lambda-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "Errors"
  namespace           = "AWS/Lambda"
  period              = "300"
  statistic           = "Sum"
  threshold           = "5"
  alarm_description   = "This metric monitors lambda errors for data ingestion"
  treat_missing_data  = "notBreaching"

  dimensions = {
    FunctionName = module.data_ingestion.lambda_function_name
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Glue Job Failures
resource "aws_cloudwatch_metric_alarm" "glue_job_failures" {
  alarm_name          = "${local.resource_prefix}-glue-job-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "glue.driver.aggregate.numFailedTasks"
  namespace           = "AWS/Glue"
  period              = "300"
  statistic           = "Sum"
  threshold           = "0"
  alarm_description   = "Alert when Glue ETL job fails"
  treat_missing_data  = "notBreaching"

  dimensions = {
    JobName = module.data_processing.benefits_etl_job_name
    JobRunId = "ALL"
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# Step Functions Execution Failures
resource "aws_cloudwatch_metric_alarm" "step_functions_failures" {
  alarm_name          = "${local.resource_prefix}-step-functions-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "ExecutionsFailed"
  namespace           = "AWS/States"
  period              = "300"
  statistic           = "Sum"
  threshold           = "0"
  alarm_description   = "Alert when data pipeline workflow fails"
  treat_missing_data  = "notBreaching"

  dimensions = {
    StateMachineArn = module.data_processing.step_functions_state_machine_arn
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# API Gateway 5XX Errors
resource "aws_cloudwatch_metric_alarm" "api_gateway_5xx_errors" {
  alarm_name          = "${local.resource_prefix}-api-gateway-5xx-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "5XXError"
  namespace           = "AWS/ApiGateway"
  period              = "300"
  statistic           = "Sum"
  threshold           = "10"
  alarm_description   = "Alert on high API Gateway 5XX errors"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ApiName = "${local.resource_prefix}-data-api"
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# S3 Bucket Size Alert (for cost monitoring)
resource "aws_cloudwatch_metric_alarm" "s3_bucket_size_alert" {
  for_each = module.lakehouse_storage.lakehouse_bucket_ids
  
  alarm_name          = "${local.resource_prefix}-s3-${each.key}-size-alert"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "BucketSizeBytes"
  namespace           = "AWS/S3"
  period              = "86400"
  statistic           = "Average"
  threshold           = "107374182400"  # 100 GB
  alarm_description   = "Alert when ${each.key} bucket exceeds 100GB"
  treat_missing_data  = "notBreaching"

  dimensions = {
    BucketName  = each.value
    StorageType = "StandardStorage"
  }

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# SNS Topic for Alerts
resource "aws_sns_topic" "alerts" {
  name              = "${local.resource_prefix}-platform-alerts"
  kms_master_key_id = aws_kms_key.odoss_kms.id

  tags = merge(local.common_tags, {
    Purpose = "Platform monitoring alerts"
  })
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = "platform-alerts@odoss.gov"  # Replace with actual email
}

# CloudWatch Log Insights queries
resource "aws_cloudwatch_query_definition" "error_analysis" {
  name = "${local.resource_prefix}-error-analysis"

  log_group_names = [
    "/aws/lambda/${module.data_ingestion.lambda_function_name}",
    "/aws/glue/${local.resource_prefix}",
    "/ecs/${local.resource_prefix}-jupyter-enhanced"
  ]

  query_string = <<-EOT
    fields @timestamp, @message, @logStream
    | filter @message like /ERROR/
    | sort @timestamp desc
    | limit 100
  EOT
}

resource "aws_cloudwatch_query_definition" "data_processing_performance" {
  name = "${local.resource_prefix}-data-processing-performance"

  log_group_names = [
    "/aws/glue/${local.resource_prefix}"
  ]

  query_string = <<-EOT
    fields @timestamp, @message
    | parse @message /Processed (?<records>\d+) records/
    | stats sum(records) as total_records, 
            avg(records) as avg_records,
            count() as job_runs
    by bin(5m)
  EOT
}

# Cost Monitoring
# Note: AWS Budgets is not available in GovCloud
# Alternative: Use CloudWatch metrics for cost monitoring via Cost Explorer API
# or implement tagging-based cost allocation reports

# X-Ray Service Map
resource "aws_xray_sampling_rule" "data_platform" {
  rule_name      = "${local.resource_prefix}-sampling"
  priority       = 1000
  version        = 1
  reservoir_size = 1
  fixed_rate     = 0.1
  url_path       = "*"
  host           = "*"
  http_method    = "*"
  service_type   = "*"
  service_name   = "*"
  resource_arn   = "*"

  attributes = {
    Project = "ODOSS"
  }
}

# EventBridge Rule for Data Pipeline Monitoring
resource "aws_cloudwatch_event_rule" "pipeline_monitoring" {
  name        = "${local.resource_prefix}-pipeline-monitoring"
  description = "Monitor data pipeline executions"

  event_pattern = jsonencode({
    source      = ["aws.states"]
    detail-type = ["Step Functions Execution Status Change"]
    detail = {
      stateMachineArn = [module.data_processing.step_functions_state_machine_arn]
      status          = ["FAILED", "TIMED_OUT", "ABORTED"]
    }
  })
}

resource "aws_cloudwatch_event_target" "sns" {
  rule      = aws_cloudwatch_event_rule.pipeline_monitoring.name
  target_id = "SendToSNS"
  arn       = aws_sns_topic.alerts.arn
}

# Outputs for monitoring
output "monitoring_dashboard_url" {
  description = "URL to the main platform monitoring dashboard"
  value       = "https://console.aws.amazon.com/cloudwatch/home?region=${local.region}#dashboards:name=${aws_cloudwatch_dashboard.odoss_platform_dashboard.dashboard_name}"
}

output "alerts_topic_arn" {
  description = "ARN of the SNS topic for platform alerts"
  value       = aws_sns_topic.alerts.arn
}