output "api_gateway_id" {
  description = "ID of the API Gateway REST API"
  value       = var.enable_api_gateway ? aws_api_gateway_rest_api.data_api[0].id : ""
}

output "api_gateway_arn" {
  description = "ARN of the API Gateway REST API"
  value       = var.enable_api_gateway ? aws_api_gateway_rest_api.data_api[0].arn : ""
}

output "api_gateway_invoke_url" {
  description = "Invoke URL for the API Gateway"
  value       = var.enable_api_gateway ? "https://${aws_api_gateway_rest_api.data_api[0].id}.execute-api.${data.aws_region.current.name}.amazonaws.com/${aws_api_gateway_stage.api_stage[0].stage_name}" : ""
}

output "api_gateway_stage_name" {
  description = "Name of the API Gateway stage"
  value       = var.enable_api_gateway ? aws_api_gateway_stage.api_stage[0].stage_name : ""
}

output "api_key_id" {
  description = "ID of the API key"
  value       = var.enable_api_gateway && var.api_gateway_config.enable_api_key ? aws_api_gateway_api_key.api_key[0].id : ""
}

output "api_key_value" {
  description = "Value of the API key"
  value       = var.enable_api_gateway && var.api_gateway_config.enable_api_key ? aws_api_gateway_api_key.api_key[0].value : ""
  sensitive   = true
}

output "vpc_endpoint_id" {
  description = "ID of the API Gateway VPC endpoint"
  value       = var.enable_api_gateway && var.api_gateway_config.endpoint_type == "PRIVATE" ? aws_vpc_endpoint.api_gateway[0].id : ""
}

output "lambda_eligibility_api_arn" {
  description = "ARN of the eligibility API Lambda function"
  value       = var.enable_api_gateway ? aws_lambda_function.eligibility_api[0].arn : ""
}

output "enhanced_jupyter_task_definition_arn" {
  description = "ARN of the enhanced Jupyter task definition"
  value       = var.jupyter_task_definition_arn != "" ? var.jupyter_task_definition_arn : aws_ecs_task_definition.jupyter_enhanced[0].arn
}

output "jupyter_task_role_arn" {
  description = "ARN of the Jupyter task role"
  value       = var.jupyter_task_definition_arn != "" ? "" : aws_iam_role.jupyter_task_role[0].arn
}