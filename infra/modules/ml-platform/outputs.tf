output "sagemaker_domain_id" {
  description = "ID of the SageMaker domain"
  value       = aws_sagemaker_domain.ml_domain.id
}

output "sagemaker_domain_arn" {
  description = "ARN of the SageMaker domain"
  value       = aws_sagemaker_domain.ml_domain.arn
}

output "sagemaker_domain_url" {
  description = "URL of the SageMaker domain"
  value       = aws_sagemaker_domain.ml_domain.url
}

output "sagemaker_execution_role_arn" {
  description = "ARN of the SageMaker execution role"
  value       = aws_iam_role.sagemaker_execution_role.arn
}

output "sagemaker_user_role_arn" {
  description = "ARN of the SageMaker user role"
  value       = aws_iam_role.sagemaker_user_role.arn
}

output "data_scientist_profile_arn" {
  description = "ARN of the data scientist user profile"
  value       = aws_sagemaker_user_profile.data_scientist.arn
}

output "ml_artifacts_bucket_id" {
  description = "ID of the ML artifacts bucket"
  value       = aws_s3_bucket.ml_artifacts.id
}

output "ml_artifacts_bucket_arn" {
  description = "ARN of the ML artifacts bucket"
  value       = aws_s3_bucket.ml_artifacts.arn
}

output "feature_store_bucket_id" {
  description = "ID of the feature store bucket"
  value       = var.enable_feature_store ? aws_s3_bucket.feature_store[0].id : ""
}

output "model_package_group_arn" {
  description = "ARN of the model package group for eligibility models"
  value       = var.enable_model_registry ? aws_sagemaker_model_package_group.eligibility_models[0].arn : ""
}

output "feature_group_arn" {
  description = "ARN of the benefits feature group"
  value       = var.enable_feature_store ? aws_sagemaker_feature_group.benefits_features[0].arn : ""
}

output "sagemaker_security_group_id" {
  description = "ID of the SageMaker security group"
  value       = aws_security_group.sagemaker_sg.id
}

output "ml_dashboard_url" {
  description = "URL to the CloudWatch ML dashboard"
  value       = "https://console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.name}#dashboards:name=${aws_cloudwatch_dashboard.ml_dashboard.dashboard_name}"
}