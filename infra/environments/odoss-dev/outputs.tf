output "odoss_dev_role_arn" {
  value = aws_iam_role.odoss_dev.arn
}

output "kms_key_arn" {
  value = aws_kms_key.odoss_kms.arn
}

