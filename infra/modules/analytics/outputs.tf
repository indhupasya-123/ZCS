output "athena_workgroup_name" {
  description = "Name of the Athena workgroup"
  value       = aws_athena_workgroup.odoss_analytics.name
}

output "athena_workgroup_arn" {
  description = "ARN of the Athena workgroup"
  value       = aws_athena_workgroup.odoss_analytics.arn
}

output "athena_execution_role_arn" {
  description = "ARN of the Athena execution role"
  value       = aws_iam_role.athena_execution_role.arn
}

output "athena_named_query_ids" {
  description = "Map of named query names to IDs"
  value = {
    eligibility_overlaps = var.create_sample_queries ? aws_athena_named_query.eligibility_overlaps[0].id : ""
    program_statistics   = var.create_sample_queries ? aws_athena_named_query.program_statistics[0].id : ""
    data_quality_report  = var.create_sample_queries ? aws_athena_named_query.data_quality_report[0].id : ""
    cross_program_insights = var.create_sample_queries ? aws_athena_named_query.cross_program_insights[0].id : ""
  }
}

output "data_analyst_user_name" {
  description = "Name of the data analyst IAM user"
  value       = aws_iam_user.data_analyst.name
}

output "data_analyst_user_arn" {
  description = "ARN of the data analyst IAM user"
  value       = aws_iam_user.data_analyst.arn
}

output "analytics_dashboard_url" {
  description = "URL to the CloudWatch analytics dashboard"
  value       = "https://console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.name}#dashboards:name=${aws_cloudwatch_dashboard.analytics_dashboard.dashboard_name}"
}