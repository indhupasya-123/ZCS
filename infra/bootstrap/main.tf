provider "aws" {
  region = "us-gov-west-1"
  profile = "odoss-dev"
}

resource "aws_s3_bucket" "tf_state" {
  bucket = "odoss-tfstate-dev"
  acl    = "private"

  versioning {
    enabled = true
  }

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        sse_algorithm = "AES256"
      }
    }
  }

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name = "ODOSS Terraform State Bucket"
  }
}

resource "aws_dynamodb_table" "tf_lock" {
  name         = "odoss-tf-lock-dev"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  tags = {
    Name = "ODOSS Terraform Lock Table"
  }
}

