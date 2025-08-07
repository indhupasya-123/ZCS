output "lakehouse_bucket_ids" {
  description = "Map of data zone to bucket IDs"
  value       = { for k, v in aws_s3_bucket.lakehouse : k => v.id }
}

output "lakehouse_bucket_arns" {
  description = "Map of data zone to bucket ARNs"
  value       = { for k, v in aws_s3_bucket.lakehouse : k => v.arn }
}

output "glue_scripts_bucket_id" {
  description = "ID of the Glue scripts bucket"
  value       = aws_s3_bucket.glue_scripts.id
}

output "glue_scripts_bucket_arn" {
  description = "ARN of the Glue scripts bucket"
  value       = aws_s3_bucket.glue_scripts.arn
}

output "athena_results_bucket_id" {
  description = "ID of the Athena results bucket"
  value       = aws_s3_bucket.athena_results.id
}

output "athena_results_bucket_arn" {
  description = "ARN of the Athena results bucket"
  value       = aws_s3_bucket.athena_results.arn
}

output "glue_catalog_database_name" {
  description = "Name of the Glue catalog database"
  value       = var.enable_data_catalog ? aws_glue_catalog_database.odoss_catalog[0].name : ""
}

output "datalake_admin_role_arn" {
  description = "ARN of the data lake administrator role"
  value       = aws_iam_role.datalake_admin_role.arn
}

output "datalake_admin_role_name" {
  description = "Name of the data lake administrator role"
  value       = aws_iam_role.datalake_admin_role.name
}