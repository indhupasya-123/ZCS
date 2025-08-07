locals {
  ci_trust_policy   = file("${path.module}/policies/trust-ci.json")
  dev_trust_policy  = file("${path.module}/policies/trust-dev.json")
}

resource "aws_iam_role" "odoss_dev" {
  name               = "ODOSSDevRole"
  assume_role_policy = local.dev_trust_policy
  tags               = var.tags
}

resource "aws_iam_role" "odoss_prod" {
  name               = "ODOSSProdRole"
  assume_role_policy = local.dev_trust_policy
  tags               = var.tags
}

resource "aws_iam_role" "security_ops" {
  name               = "SecurityOpsRole"
  assume_role_policy = local.dev_trust_policy
  tags               = var.tags
}

resource "aws_iam_role" "audit_read_only" {
  name               = "AuditReadOnlyRole"
  assume_role_policy = local.dev_trust_policy
  tags               = var.tags
}

resource "aws_iam_role" "ci_cd_execution" {
  name               = "CICDPipelineExecutionRole"
  assume_role_policy = local.ci_trust_policy
  tags               = var.tags
}

resource "aws_iam_role" "cross_account" {
  name               = "CrossAccountAssumeRole"
  assume_role_policy = local.dev_trust_policy
  tags               = var.tags
}

