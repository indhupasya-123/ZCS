# VPC Endpoints for ECR in GovCloud
# These endpoints allow private connectivity to ECR without going through the internet

# Data sources for existing resources
data "aws_vpc" "existing" {
  id = local.vpc_id
}

data "aws_subnet" "private_subnet_a" {
  id = local.private_subnet_ids[0]
}

data "aws_subnet" "private_subnet_b" {
  id = local.private_subnet_ids[1]
}

# Security Group for VPC Endpoints
resource "aws_security_group" "vpc_endpoints" {
  name_prefix = "${local.environment}-vpc-endpoints-"
  vpc_id      = data.aws_vpc.existing.id
  description = "Security group for VPC endpoints"

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.existing.cidr_block]
    description = "HTTPS from VPC"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${local.environment}-vpc-endpoints-sg"
  })
}

# ECR API VPC Endpoint
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.environment}-ecr-api-endpoint"
  })
}

# ECR DKR VPC Endpoint
resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.environment}-ecr-dkr-endpoint"
  })
}

# S3 Gateway VPC Endpoint (for ECR layers)
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = data.aws_vpc.existing.id
  service_name      = "com.amazonaws.us-gov-west-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = concat(
    [module.networking.public_route_table_id],
    module.networking.private_route_table_ids
  )

  tags = merge(local.common_tags, {
    Name = "${local.environment}-s3-gateway-endpoint"
  })
}

# CloudWatch Logs VPC Endpoint (for ECS task logs)
resource "aws_vpc_endpoint" "logs" {
  vpc_id              = data.aws_vpc.existing.id
  service_name        = "com.amazonaws.us-gov-west-1.logs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [data.aws_subnet.private_subnet_a.id, data.aws_subnet.private_subnet_b.id]
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = merge(local.common_tags, {
    Name = "${local.environment}-logs-endpoint"
  })
}