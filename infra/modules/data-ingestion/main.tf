resource "aws_s3_bucket" "ingestion" {
  bucket = "${var.resource_prefix}-data-ingestion"
  
  tags = merge(var.common_tags, {
    Name               = "${var.resource_prefix}-data-ingestion"
    Purpose           = "Raw data file uploads"
    DataClassification = "Government-Sensitive"
  })
}

resource "aws_s3_bucket_versioning" "ingestion" {
  bucket = aws_s3_bucket.ingestion.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "ingestion" {
  bucket = aws_s3_bucket.ingestion.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "ingestion" {
  bucket = aws_s3_bucket.ingestion.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "ingestion" {
  bucket = aws_s3_bucket.ingestion.id

  rule {
    id     = "archive-old-files"
    status = "Enabled"

    filter {}

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }

    transition {
      days          = 90
      storage_class = "GLACIER"
    }
  }
}

# Lambda layer for common dependencies
resource "aws_lambda_layer_version" "data_processing_layer" {
  filename   = "${path.module}/lambda_layer.zip"
  layer_name = "${var.resource_prefix}-data-processing-layer"

  compatible_runtimes = ["python3.9"]

  description = "Common dependencies for data processing (pandas, numpy, etc.)"
}

# Lambda execution role
resource "aws_iam_role" "lambda_execution_role" {
  name = "${var.resource_prefix}-lambda-file-processor-role"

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

# Lambda policy for S3 access
resource "aws_iam_role_policy" "lambda_s3_policy" {
  name = "lambda-s3-access"
  role = aws_iam_role.lambda_execution_role.id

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
        Resource = [
          aws_s3_bucket.ingestion.arn,
          "${aws_s3_bucket.ingestion.arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey"
        ]
        Resource = var.kms_key_arn
      }
    ]
  })
}

# Lambda policy for VPC access
resource "aws_iam_role_policy_attachment" "lambda_vpc_execution" {
  policy_arn = "arn:aws-us-gov:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
  role       = aws_iam_role.lambda_execution_role.name
}

# Lambda function for file processing
resource "aws_lambda_function" "file_processor" {
  filename         = "${path.module}/lambda_function.zip"
  function_name    = "${var.resource_prefix}-file-processor"
  role            = aws_iam_role.lambda_execution_role.arn
  handler         = "lambda_function.lambda_handler"
  source_code_hash = filebase64sha256("${path.module}/lambda_function.zip")
  runtime         = "python3.9"
  timeout         = 300
  memory_size     = 1024

  layers = [aws_lambda_layer_version.data_processing_layer.arn]

  environment {
    variables = {
      ENVIRONMENT           = var.environment
      MAX_FILE_SIZE_MB     = var.max_file_size_mb
      ALLOWED_EXTENSIONS   = join(",", var.allowed_file_extensions)
      KMS_KEY_ID          = var.kms_key_arn
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda_sg.id]
  }

  tags = merge(var.common_tags, {
    Name    = "${var.resource_prefix}-file-processor"
    Purpose = "Process uploaded data files"
  })
}

# Security group for Lambda
resource "aws_security_group" "lambda_sg" {
  name        = "${var.resource_prefix}-lambda-file-processor-sg"
  description = "Security group for file processor Lambda"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, {
    Name = "${var.resource_prefix}-lambda-file-processor-sg"
  })
}

# Lambda permission for S3 to invoke
resource "aws_lambda_permission" "allow_s3_invoke" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.file_processor.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.ingestion.arn
}

# S3 bucket notification
resource "aws_s3_bucket_notification" "file_upload_trigger" {
  bucket = aws_s3_bucket.ingestion.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.file_processor.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "raw/"
    filter_suffix       = ".csv"
  }

  lambda_function {
    lambda_function_arn = aws_lambda_function.file_processor.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "raw/"
    filter_suffix       = ".xlsx"
  }

  lambda_function {
    lambda_function_arn = aws_lambda_function.file_processor.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "raw/"
    filter_suffix       = ".xls"
  }

  depends_on = [aws_lambda_permission.allow_s3_invoke]
}

# CloudWatch log group for Lambda
resource "aws_cloudwatch_log_group" "file_processor_logs" {
  name              = "/aws/lambda/${aws_lambda_function.file_processor.function_name}"
  retention_in_days = 7

  tags = var.common_tags
}