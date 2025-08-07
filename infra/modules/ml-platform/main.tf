# S3 bucket for ML artifacts
resource "aws_s3_bucket" "ml_artifacts" {
  bucket = "${var.resource_prefix}-ml-artifacts"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-ml-artifacts"
    Purpose = "ML model artifacts and datasets"
  })
}

resource "aws_s3_bucket_versioning" "ml_artifacts" {
  bucket = aws_s3_bucket.ml_artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ml_artifacts" {
  bucket = aws_s3_bucket.ml_artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# S3 bucket for feature store
resource "aws_s3_bucket" "feature_store" {
  count  = var.enable_feature_store ? 1 : 0
  bucket = "${var.resource_prefix}-feature-store"
  
  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-feature-store"
    Purpose = "SageMaker Feature Store offline storage"
  })
}

resource "aws_s3_bucket_server_side_encryption_configuration" "feature_store" {
  count  = var.enable_feature_store ? 1 : 0
  bucket = aws_s3_bucket.feature_store[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

# IAM Role for SageMaker Execution
resource "aws_iam_role" "sagemaker_execution_role" {
  name = "${var.resource_prefix}-sagemaker-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "sagemaker.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

# SageMaker execution policy
resource "aws_iam_role_policy" "sagemaker_execution_policy" {
  name = "sagemaker-execution-policy"
  role = aws_iam_role.sagemaker_execution_role.id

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
            aws_s3_bucket.ml_artifacts.arn,
            "${aws_s3_bucket.ml_artifacts.arn}/*"
          ],
          var.enable_feature_store ? [
            aws_s3_bucket.feature_store[0].arn,
            "${aws_s3_bucket.feature_store[0].arn}/*"
          ] : []
        )
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams"
        ]
        Resource = "arn:aws-us-gov:logs:*:*:*"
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
      }
    ]
  })
}

# Attach AWS managed policies
resource "aws_iam_role_policy_attachment" "sagemaker_full_access" {
  policy_arn = "arn:aws-us-gov:iam::aws:policy/AmazonSageMakerFullAccess"
  role       = aws_iam_role.sagemaker_execution_role.name
}

# Security group for SageMaker
resource "aws_security_group" "sagemaker_sg" {
  name        = "${var.resource_prefix}-sagemaker-sg"
  description = "Security group for SageMaker domain"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-sagemaker-sg"
  })
}

# SageMaker Domain
resource "aws_sagemaker_domain" "ml_domain" {
  domain_name = "${var.resource_prefix}-ml-domain"
  auth_mode   = var.sagemaker_domain_config.auth_mode
  vpc_id      = var.vpc_id
  subnet_ids  = var.private_subnet_ids

  default_user_settings {
    execution_role = aws_iam_role.sagemaker_execution_role.arn
    
    jupyter_server_app_settings {
      default_resource_spec {
        # GovCloud only supports "system" instance type for JupyterServer
        instance_type = "system"
        lifecycle_config_arn = aws_sagemaker_studio_lifecycle_config.jupyter_config.arn
      }
    }

    kernel_gateway_app_settings {
      default_resource_spec {
        instance_type = var.sagemaker_domain_config.default_kernel_gateway_instance_type
        lifecycle_config_arn = aws_sagemaker_studio_lifecycle_config.kernel_config.arn
      }
    }

    security_groups = [aws_security_group.sagemaker_sg.id]

    sharing_settings {
      notebook_output_option = "Allowed"
      s3_output_path        = "s3://${aws_s3_bucket.ml_artifacts.bucket}/sharing/"
      s3_kms_key_id         = var.kms_key_arn
    }
  }

  default_space_settings {
    execution_role = aws_iam_role.sagemaker_execution_role.arn
    
    jupyter_server_app_settings {
      default_resource_spec {
        # GovCloud only supports "system" instance type for JupyterServer
        instance_type = "system"
      }
    }
    
    kernel_gateway_app_settings {
      default_resource_spec {
        instance_type = var.sagemaker_domain_config.default_kernel_gateway_instance_type
      }
    }
  }

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-ml-domain"
    Purpose = "ML model development and training"
  })
}

# Studio Lifecycle Configurations
resource "aws_sagemaker_studio_lifecycle_config" "jupyter_config" {
  studio_lifecycle_config_name     = "${var.resource_prefix}-jupyter-lifecycle"
  studio_lifecycle_config_app_type = "JupyterServer"

  studio_lifecycle_config_content = base64encode(<<-EOT
    #!/bin/bash
    set -e
    
    # Install additional packages for benefits analysis
    pip install --upgrade pip
    pip install pandas numpy scikit-learn xgboost lightgbm matplotlib seaborn plotly
    pip install boto3 awswrangler pyathena
    
    # Configure Git
    git config --global user.name "ODOSS Data Scientist"
    git config --global user.email "datascience@odoss.gov"
    
    # Create useful directories
    mkdir -p /home/sagemaker-user/datasets
    mkdir -p /home/sagemaker-user/models
    mkdir -p /home/sagemaker-user/notebooks
    
    echo "Jupyter environment configured for ODOSS ML platform"
  EOT
  )

  tags = var.common_tags
}

resource "aws_sagemaker_studio_lifecycle_config" "kernel_config" {
  studio_lifecycle_config_name     = "${var.resource_prefix}-kernel-lifecycle"
  studio_lifecycle_config_app_type = "KernelGateway"

  studio_lifecycle_config_content = base64encode(<<-EOT
    #!/bin/bash
    set -e
    
    # Install ML libraries
    conda install -y pandas numpy scikit-learn
    pip install xgboost lightgbm catboost
    pip install shap lime yellowbrick
    
    echo "Kernel environment configured"
  EOT
  )

  tags = var.common_tags
}

# SageMaker User Profile for Data Scientists
resource "aws_sagemaker_user_profile" "data_scientist" {
  domain_id         = aws_sagemaker_domain.ml_domain.id
  user_profile_name = "${var.resource_prefix}-data-scientist"
  
  user_settings {
    execution_role = aws_iam_role.sagemaker_user_role.arn
    
    jupyter_server_app_settings {
      default_resource_spec {
        instance_type = "system"
      }
    }
  }

  tags = merge(var.common_tags, {
    Purpose = "Data scientist user profile"
  })
}

# IAM Role for SageMaker User
resource "aws_iam_role" "sagemaker_user_role" {
  name = "${var.resource_prefix}-sagemaker-user-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "sagemaker.amazonaws.com"
        }
      }
    ]
  })

  tags = var.common_tags
}

resource "aws_iam_role_policy_attachment" "sagemaker_user_full_access" {
  policy_arn = "arn:aws-us-gov:iam::aws:policy/AmazonSageMakerFullAccess"
  role       = aws_iam_role.sagemaker_user_role.name
}

# Model Registry
resource "aws_sagemaker_model_package_group" "eligibility_models" {
  count                           = var.enable_model_registry ? 1 : 0
  model_package_group_name        = "${var.resource_prefix}-eligibility-models"
  model_package_group_description = "ML models for benefits eligibility prediction"
  
  tags = merge(var.common_tags, {
    ModelType = "EligibilityPrediction"
    Purpose   = "Model versioning and registry"
  })
}

# Feature Store - Feature Group for benefits data
resource "aws_sagemaker_feature_group" "benefits_features" {
  count                    = var.enable_feature_store ? 1 : 0
  feature_group_name       = "${var.resource_prefix}-benefits-features"
  record_identifier_feature_name = "recipient_id"
  event_time_feature_name  = "event_time"
  
  feature_definition {
    feature_name = "recipient_id"
    feature_type = "String"
  }
  
  feature_definition {
    feature_name = "event_time"
    feature_type = "String"
  }
  
  feature_definition {
    feature_name = "age"
    feature_type = "Integral"
  }
  
  feature_definition {
    feature_name = "income_level"
    feature_type = "Fractional"
  }
  
  feature_definition {
    feature_name = "household_size"
    feature_type = "Integral"
  }
  
  feature_definition {
    feature_name = "disability_status"
    feature_type = "String"
  }
  
  feature_definition {
    feature_name = "veteran_status"
    feature_type = "String"
  }
  
  offline_store_config {
    s3_storage_config {
      s3_uri = "s3://${aws_s3_bucket.feature_store[0].bucket}/offline-store/"
      
      kms_key_id = var.kms_key_arn
    }
    
    disable_glue_table_creation = false
  }
  
  online_store_config {
    enable_online_store = true
    
    security_config {
      kms_key_id = var.kms_key_arn
    }
  }
  
  role_arn = aws_iam_role.sagemaker_execution_role.arn
  
  tags = merge(var.common_tags, {
    Purpose = "Feature store for ML models"
  })
}

# CloudWatch Log Groups for ML monitoring
resource "aws_cloudwatch_log_group" "sagemaker_logs" {
  name              = "/aws/sagemaker/${var.resource_prefix}"
  retention_in_days = 30

  tags = var.common_tags
}

# CloudWatch Dashboard for ML monitoring
resource "aws_cloudwatch_dashboard" "ml_dashboard" {
  dashboard_name = "${var.resource_prefix}-ml-dashboard"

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
            ["AWS/SageMaker", "ModelLatency", { stat = "Average" }],
            [".", "ModelInvocations", { stat = "Sum" }],
            [".", "ModelErrors", { stat = "Sum" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = data.aws_region.current.name
          title   = "Model Performance Metrics"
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
            ["AWS/SageMaker", "CPUUtilization", { stat = "Average" }],
            [".", "MemoryUtilization", { stat = "Average" }],
            [".", "GPUUtilization", { stat = "Average" }]
          ]
          view    = "timeSeries"
          stacked = false
          region  = data.aws_region.current.name
          title   = "Resource Utilization"
          period  = 300
        }
      }
    ]
  })
}

data "aws_region" "current" {}