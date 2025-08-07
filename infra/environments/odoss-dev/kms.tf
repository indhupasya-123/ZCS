resource "aws_kms_key" "odoss_kms" {
  description             = "ODOSS Dev KMS key"
  enable_key_rotation     = true
  deletion_window_in_days = 10

  tags = var.tags
}

resource "aws_kms_alias" "odoss_kms" {
  name          = "alias/odoss-dev-kms"
  target_key_id = aws_kms_key.odoss_kms.id
}

