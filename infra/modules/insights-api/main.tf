# VPC Endpoint for API Gateway (Private APIs)
resource "aws_vpc_endpoint" "api_gateway" {
  count             = var.enable_api_gateway && var.api_gateway_config.endpoint_type == "PRIVATE" ? 1 : 0
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.us-gov-west-1.execute-api"
  vpc_endpoint_type = "Interface"
  
  subnet_ids         = var.private_subnet_ids
  security_group_ids = [aws_security_group.api_gateway_endpoint_sg[0].id]
  
  private_dns_enabled = true
  
  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-api-gateway-endpoint"
  })
}

# Security Group for API Gateway VPC Endpoint
resource "aws_security_group" "api_gateway_endpoint_sg" {
  count       = var.enable_api_gateway && var.api_gateway_config.endpoint_type == "PRIVATE" ? 1 : 0
  name        = "${var.resource_prefix}-api-gateway-endpoint-sg"
  description = "Security group for API Gateway VPC endpoint"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-api-gateway-endpoint-sg"
  })
}

data "aws_vpc" "selected" {
  id = var.vpc_id
}

# IAM Role for API Gateway
resource "aws_iam_role" "api_gateway_role" {
  count = var.enable_api_gateway ? 1 : 0
  name  = "${var.resource_prefix}-api-gateway-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "apigateway.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

# API Gateway policy for Athena access
resource "aws_iam_role_policy" "api_gateway_athena_policy" {
  count = var.enable_api_gateway ? 1 : 0
  name  = "api-gateway-athena-access"
  role  = aws_iam_role.api_gateway_role[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults",
          "athena:StopQueryExecution"
        ]
        Resource = [
          "arn:aws-us-gov:athena:*:*:workgroup/${var.athena_workgroup_name}",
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
        Resource = concat(
          values(var.lakehouse_bucket_arns),
          [for arn in values(var.lakehouse_bucket_arns) : "${arn}/*"]
        )
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetTable",
          "glue:GetTables"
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
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws-us-gov:logs:*:*:*"
      }
    ]
  })
}

# API Gateway REST API
resource "aws_api_gateway_rest_api" "data_api" {
  count       = var.enable_api_gateway ? 1 : 0
  name        = "${var.resource_prefix}-data-api"
  description = "ODOSS Benefits Data API"
  
  endpoint_configuration {
    types            = [var.api_gateway_config.endpoint_type]
    vpc_endpoint_ids = var.api_gateway_config.endpoint_type == "PRIVATE" ? [aws_vpc_endpoint.api_gateway[0].id] : []
  }
  
  # Resource policy for private API
  policy = var.api_gateway_config.endpoint_type == "PRIVATE" ? jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = "*"
        Action = "execute-api:Invoke"
        Resource = "execute-api:/*"
        Condition = {
          StringEquals = {
            "aws:SourceVpce" = aws_vpc_endpoint.api_gateway[0].id
          }
        }
      }
    ]
  }) : null
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-data-api"
    Purpose = "Secure data access API"
  })
}

# API Gateway Resource - /eligibility
resource "aws_api_gateway_resource" "eligibility" {
  count       = var.enable_api_gateway ? 1 : 0
  rest_api_id = aws_api_gateway_rest_api.data_api[0].id
  parent_id   = aws_api_gateway_rest_api.data_api[0].root_resource_id
  path_part   = "eligibility"
}

# API Gateway Resource - /analytics
resource "aws_api_gateway_resource" "analytics" {
  count       = var.enable_api_gateway ? 1 : 0
  rest_api_id = aws_api_gateway_rest_api.data_api[0].id
  parent_id   = aws_api_gateway_rest_api.data_api[0].root_resource_id
  path_part   = "analytics"
}

# Lambda function for API backend
resource "aws_iam_role" "lambda_api_role" {
  count = var.enable_api_gateway ? 1 : 0
  name  = "${var.resource_prefix}-lambda-api-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "lambda_api_basic" {
  count      = var.enable_api_gateway ? 1 : 0
  policy_arn = "arn:aws-us-gov:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
  role       = aws_iam_role.lambda_api_role[0].name
}

resource "aws_iam_role_policy" "lambda_api_athena" {
  count = var.enable_api_gateway ? 1 : 0
  name  = "lambda-api-athena-access"
  role  = aws_iam_role.lambda_api_role[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "athena:StartQueryExecution",
          "athena:GetQueryExecution",
          "athena:GetQueryResults"
        ]
        Resource = [
          "arn:aws-us-gov:athena:*:*:workgroup/${var.athena_workgroup_name}",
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
          "arn:aws-us-gov:s3:::${var.resource_prefix}-athena-results",
          "arn:aws-us-gov:s3:::${var.resource_prefix}-athena-results/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "glue:GetDatabase",
          "glue:GetTable"
        ]
        Resource = "*"
      }
    ]
  })
}

# Lambda function for eligibility API
resource "aws_lambda_function" "eligibility_api" {
  count            = var.enable_api_gateway ? 1 : 0
  filename         = "${path.module}/lambda_eligibility.zip"
  function_name    = "${var.resource_prefix}-eligibility-api"
  role            = aws_iam_role.lambda_api_role[0].arn
  handler         = "lambda_function.lambda_handler"
  source_code_hash = filebase64sha256("${path.module}/lambda_eligibility.zip")
  runtime         = "python3.9"
  timeout         = 30

  environment {
    variables = {
      ATHENA_WORKGROUP = var.athena_workgroup_name
      DATABASE_NAME    = var.glue_catalog_database_name
      RESULTS_BUCKET   = "${var.resource_prefix}-athena-results"
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda_api_sg[0].id]
  }

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-eligibility-api"
    Purpose = "API backend for eligibility queries"
  })
}

# Security Group for Lambda API functions
resource "aws_security_group" "lambda_api_sg" {
  count       = var.enable_api_gateway ? 1 : 0
  name        = "${var.resource_prefix}-lambda-api-sg"
  description = "Security group for Lambda API functions"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-lambda-api-sg"
  })
}

# API Gateway Method - GET /eligibility
resource "aws_api_gateway_method" "get_eligibility" {
  count            = var.enable_api_gateway ? 1 : 0
  rest_api_id      = aws_api_gateway_rest_api.data_api[0].id
  resource_id      = aws_api_gateway_resource.eligibility[0].id
  http_method      = "GET"
  authorization    = var.api_gateway_config.enable_api_key ? "AWS_IAM" : "NONE"
  api_key_required = var.api_gateway_config.enable_api_key
}

# Lambda integration
resource "aws_api_gateway_integration" "eligibility_lambda" {
  count                   = var.enable_api_gateway ? 1 : 0
  rest_api_id             = aws_api_gateway_rest_api.data_api[0].id
  resource_id             = aws_api_gateway_resource.eligibility[0].id
  http_method             = aws_api_gateway_method.get_eligibility[0].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.eligibility_api[0].invoke_arn
}

# Lambda permission for API Gateway
resource "aws_lambda_permission" "api_gateway_lambda" {
  count         = var.enable_api_gateway ? 1 : 0
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.eligibility_api[0].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.data_api[0].execution_arn}/*/*"
}

# API Deployment
resource "aws_api_gateway_deployment" "api_deployment" {
  count       = var.enable_api_gateway ? 1 : 0
  rest_api_id = aws_api_gateway_rest_api.data_api[0].id
  
  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.eligibility[0].id,
      aws_api_gateway_method.get_eligibility[0].id,
      aws_api_gateway_integration.eligibility_lambda[0].id,
    ]))
  }
  
  lifecycle {
    create_before_destroy = true
  }
}

# API Stage
resource "aws_api_gateway_stage" "api_stage" {
  count         = var.enable_api_gateway ? 1 : 0
  deployment_id = aws_api_gateway_deployment.api_deployment[0].id
  rest_api_id   = aws_api_gateway_rest_api.data_api[0].id
  stage_name    = var.environment
  
  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-api-${var.environment}"
  })
}

# Method Settings for throttling
resource "aws_api_gateway_method_settings" "api_method_settings" {
  count       = var.enable_api_gateway ? 1 : 0
  rest_api_id = aws_api_gateway_rest_api.data_api[0].id
  stage_name  = aws_api_gateway_stage.api_stage[0].stage_name
  method_path = "*/*"

  settings {
    throttling_burst_limit = var.api_gateway_config.throttle_burst_limit
    throttling_rate_limit  = var.api_gateway_config.throttle_rate_limit
  }
}

# API Key
resource "aws_api_gateway_api_key" "api_key" {
  count       = var.enable_api_gateway && var.api_gateway_config.enable_api_key ? 1 : 0
  name        = "${var.resource_prefix}-api-key"
  description = "API key for ODOSS data access"
  
  tags = var.common_tags
}

# Usage Plan
resource "aws_api_gateway_usage_plan" "api_usage_plan" {
  count       = var.enable_api_gateway && var.api_gateway_config.enable_usage_plan ? 1 : 0
  name        = "${var.resource_prefix}-usage-plan"
  description = "Usage plan for ODOSS API"

  api_stages {
    api_id = aws_api_gateway_rest_api.data_api[0].id
    stage  = aws_api_gateway_stage.api_stage[0].stage_name
  }

  throttle_settings {
    rate_limit  = var.api_gateway_config.throttle_rate_limit
    burst_limit = var.api_gateway_config.throttle_burst_limit
  }
  
  quota_settings {
    limit  = 10000
    period = "DAY"
  }
}

# Usage Plan Key
resource "aws_api_gateway_usage_plan_key" "api_usage_plan_key" {
  count         = var.enable_api_gateway && var.api_gateway_config.enable_api_key && var.api_gateway_config.enable_usage_plan ? 1 : 0
  key_id        = aws_api_gateway_api_key.api_key[0].id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.api_usage_plan[0].id
}

# Enhanced Jupyter ECS Task Definition
resource "aws_ecs_task_definition" "jupyter_enhanced" {
  count                    = var.jupyter_task_definition_arn != "" ? 0 : 1
  family                   = "${var.resource_prefix}-jupyter-enhanced"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 2048
  memory                   = 4096
  execution_role_arn       = aws_iam_role.ecs_task_execution_role[0].arn
  task_role_arn           = aws_iam_role.jupyter_task_role[0].arn

  container_definitions = jsonencode([
    {
      name  = "jupyter-enhanced"
      image = "jupyter/datascience-notebook:latest"
      
      environment = [
        {
          name  = "ATHENA_WORKGROUP"
          value = var.athena_workgroup_name
        },
        {
          name  = "GLUE_DATABASE"
          value = var.glue_catalog_database_name
        },
        {
          name  = "S3_LAKEHOUSE_BUCKET_RAW"
          value = lookup(var.lakehouse_bucket_arns, "raw", "")
        },
        {
          name  = "S3_LAKEHOUSE_BUCKET_SILVER"
          value = lookup(var.lakehouse_bucket_arns, "silver", "")
        },
        {
          name  = "S3_LAKEHOUSE_BUCKET_GOLD"
          value = lookup(var.lakehouse_bucket_arns, "gold", "")
        }
      ]
      
      portMappings = [
        {
          containerPort = 8888
          hostPort      = 8888
          protocol      = "tcp"
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = "/ecs/${var.resource_prefix}-jupyter-enhanced"
          awslogs-region        = data.aws_region.current.name
          awslogs-stream-prefix = "ecs"
        }
      }
      
      essential = true
    }
  ])
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-jupyter-enhanced"
    Purpose = "Enhanced Jupyter with data lake access"
  })
}

# IAM Roles for Enhanced Jupyter
resource "aws_iam_role" "ecs_task_execution_role" {
  count = var.jupyter_task_definition_arn != "" ? 0 : 1
  name  = "${var.resource_prefix}-ecs-task-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_role_policy" {
  count      = var.jupyter_task_definition_arn != "" ? 0 : 1
  policy_arn = "arn:aws-us-gov:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
  role       = aws_iam_role.ecs_task_execution_role[0].name
}

resource "aws_iam_role" "jupyter_task_role" {
  count = var.jupyter_task_definition_arn != "" ? 0 : 1
  name  = "${var.resource_prefix}-jupyter-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy" "jupyter_task_policy" {
  count = var.jupyter_task_definition_arn != "" ? 0 : 1
  name  = "jupyter-datalake-access"
  role  = aws_iam_role.jupyter_task_role[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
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
          "athena:*"
        ]
        Resource = "*"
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
        Resource = "*"
      }
    ]
  })
}

# CloudWatch Log Group for Enhanced Jupyter
resource "aws_cloudwatch_log_group" "jupyter_enhanced_logs" {
  count             = var.jupyter_task_definition_arn != "" ? 0 : 1
  name              = "/ecs/${var.resource_prefix}-jupyter-enhanced"
  retention_in_days = 7

  tags = var.common_tags
}

data "aws_region" "current" {}