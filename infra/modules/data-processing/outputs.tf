output "glue_execution_role_arn" {
  description = "ARN of the Glue execution role"
  value       = aws_iam_role.glue_execution_role.arn
}

output "glue_crawler_role_arn" {
  description = "ARN of the Glue crawler role"
  value       = aws_iam_role.glue_crawler_role.arn
}

output "benefits_etl_job_name" {
  description = "Name of the benefits ETL job"
  value       = aws_glue_job.benefits_etl.name
}

output "benefits_etl_job_arn" {
  description = "ARN of the benefits ETL job"
  value       = aws_glue_job.benefits_etl.arn
}

output "data_validator_job_name" {
  description = "Name of the data validator job"
  value       = aws_glue_job.data_validator.name
}

output "step_functions_state_machine_arn" {
  description = "ARN of the Step Functions state machine"
  value       = aws_sfn_state_machine.data_pipeline.arn
}

output "step_functions_state_machine_name" {
  description = "Name of the Step Functions state machine"
  value       = aws_sfn_state_machine.data_pipeline.name
}

output "glue_security_group_id" {
  description = "ID of the Glue security group"
  value       = aws_security_group.glue_sg.id
}

output "glue_temp_bucket_id" {
  description = "ID of the Glue temporary bucket"
  value       = aws_s3_bucket.glue_temp.id
}

output "crawler_names" {
  description = "Map of data zone to crawler names"
  value       = { for k, v in aws_glue_crawler.lakehouse_crawler : k => v.name }
}