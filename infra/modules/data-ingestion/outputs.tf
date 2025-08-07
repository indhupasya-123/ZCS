output "ingestion_bucket_id" {
  description = "The ID of the ingestion S3 bucket"
  value       = aws_s3_bucket.ingestion.id
}

output "ingestion_bucket_arn" {
  description = "The ARN of the ingestion S3 bucket"
  value       = aws_s3_bucket.ingestion.arn
}

output "lambda_function_arn" {
  description = "The ARN of the file processor Lambda function"
  value       = aws_lambda_function.file_processor.arn
}

output "lambda_function_name" {
  description = "The name of the file processor Lambda function"
  value       = aws_lambda_function.file_processor.function_name
}

output "lambda_execution_role_arn" {
  description = "The ARN of the Lambda execution role"
  value       = aws_iam_role.lambda_execution_role.arn
}

output "lambda_security_group_id" {
  description = "The ID of the Lambda security group"
  value       = aws_security_group.lambda_sg.id
}