# ODOSS Data Platform - Deployment Guide

## Pre-Deployment Checklist

### AWS Account Requirements
- [ ] AWS GovCloud account access
- [ ] Administrative IAM permissions
- [ ] Service quotas verified for:
  - S3 buckets
  - Lambda functions
  - Glue jobs
  - SageMaker endpoints
  - API Gateway APIs

### Local Environment Setup
- [ ] Terraform 1.0+ installed
- [ ] AWS CLI v2 installed
- [ ] Python 3.9+ installed
- [ ] Git configured
- [ ] VS Code or preferred IDE

### Network Requirements
- [ ] Existing VPC identified
- [ ] At least 2 private subnets
- [ ] VPC endpoints configured
- [ ] Security groups allow required traffic

## Step-by-Step Deployment

### 1. Clone Repository
```bash
git clone https://github.com/odoss/infrastructure.git
cd infrastructure
```

### 2. Configure AWS Credentials
```bash
# Set up AWS profile
aws configure --profile odoss-dev

# Export environment variables
export AWS_PROFILE=odoss-dev
export AWS_REGION=us-gov-west-1
```

### 3. Prepare Lambda Deployment Packages

Create Lambda deployment packages for the modules:

```bash
# Data ingestion Lambda
cd infra/modules/data-ingestion
python -m pip install --target ./package pandas numpy boto3
cd package
zip -r ../lambda_function.zip .
cd ..
zip -g lambda_function.zip lambda_function.py
zip -r lambda_layer.zip python/

# API Lambda
cd ../insights-api
python -m pip install --target ./package boto3
cd package
zip -r ../lambda_eligibility.zip .
cd ..
zip -g lambda_eligibility.zip lambda_eligibility.py
```

### 4. Upload Glue Scripts to S3

```bash
# Create a temporary S3 bucket for scripts
aws s3 mb s3://odoss-dev-temp-scripts --region us-gov-west-1

# Upload Glue ETL scripts
aws s3 cp infra/modules/data-processing/scripts/benefits_etl.py \
  s3://odoss-dev-temp-scripts/etl/benefits_etl.py

aws s3 cp infra/modules/data-processing/scripts/data_validator.py \
  s3://odoss-dev-temp-scripts/validation/data_validator.py
```

### 5. Initialize Terraform

```bash
cd infra/environments/odoss-dev
terraform init -upgrade
```

### 6. Create Terraform Workspace
```bash
terraform workspace new dev
terraform workspace select dev
```

### 7. Review and Customize Variables

Edit `terraform.tfvars`:
```hcl
environment = "dev"
aws_region  = "us-gov-west-1"

# Customize as needed
tags = {
  Project     = "ODOSS"
  Environment = "Development"
  ManagedBy   = "Terraform"
}
```

### 8. Plan Deployment

```bash
# Full platform deployment
terraform plan -out=lakehouse-full.plan

# Or deploy incrementally by targeting modules
terraform plan -target=module.lakehouse_storage -out=storage.plan
terraform plan -target=module.data_ingestion -out=ingestion.plan
terraform plan -target=module.data_processing -out=processing.plan
terraform plan -target=module.analytics -out=analytics.plan
terraform plan -target=module.ml_platform -out=ml.plan
terraform plan -target=module.insights_api -out=api.plan
```

### 9. Apply Infrastructure

```bash
# Apply the full platform
terraform apply lakehouse-full.plan

# Or apply incrementally
terraform apply storage.plan
terraform apply ingestion.plan
terraform apply processing.plan
terraform apply analytics.plan
terraform apply ml.plan
terraform apply api.plan
```

### 10. Verify Deployment

Run the verification script:
```bash
#!/bin/bash
# verify-deployment.sh

echo "Verifying ODOSS Data Platform Deployment..."

# Check S3 buckets
echo "Checking S3 buckets..."
aws s3 ls | grep odoss-dev

# Check Glue resources
echo "Checking Glue catalog..."
aws glue get-databases --region us-gov-west-1 | jq '.DatabaseList[].Name'

# Check Lambda functions
echo "Checking Lambda functions..."
aws lambda list-functions --region us-gov-west-1 | jq '.Functions[].FunctionName' | grep odoss

# Check Step Functions
echo "Checking Step Functions..."
aws stepfunctions list-state-machines --region us-gov-west-1 | jq '.stateMachines[].name'

# Check API Gateway
echo "Checking API Gateway..."
aws apigateway get-rest-apis --region us-gov-west-1 | jq '.items[].name'

# Check SageMaker
echo "Checking SageMaker domain..."
aws sagemaker list-domains --region us-gov-west-1 | jq '.Domains[].DomainName'
```

### 11. Post-Deployment Configuration

#### Configure SNS Email Notifications
```bash
# Update SNS subscription email
aws sns subscribe \
  --topic-arn $(terraform output -raw alerts_topic_arn) \
  --protocol email \
  --notification-endpoint your-email@domain.com
```

#### Upload Sample Data
```bash
# Create sample data
python scripts/generate_sample_data.py

# Upload to ingestion bucket
aws s3 cp sample_benefits_data.csv \
  s3://$(terraform output -raw ingestion_bucket)/raw/
```

#### Initialize Glue Crawlers
```bash
# Run crawlers to populate catalog
aws glue start-crawler --name odoss-dev-raw-crawler
aws glue start-crawler --name odoss-dev-silver-crawler
aws glue start-crawler --name odoss-dev-gold-crawler
```

#### Create SageMaker User
```bash
# Add user to SageMaker domain
aws sagemaker create-user-profile \
  --domain-id $(terraform output -raw sagemaker_domain_id) \
  --user-profile-name data-scientist-1
```

### 12. Access Resources

#### Get Access URLs
```bash
# Jupyter Notebook
echo "Jupyter URL: $(terraform output -raw jupyter_url)"

# SageMaker Studio
echo "SageMaker URL: $(terraform output -raw sagemaker_studio_url)"

# API Gateway
echo "API URL: $(terraform output -raw api_gateway_url)"

# Monitoring Dashboard
echo "Dashboard: $(terraform output -raw monitoring_dashboard_url)"
```

#### Get API Key
```bash
# Retrieve API key (sensitive)
terraform output -raw api_key_value
```

## Incremental Updates

### Adding New Glue Jobs
1. Create job script in `infra/modules/data-processing/scripts/`
2. Upload to S3 scripts bucket
3. Add job resource in `main.tf`
4. Run `terraform apply`

### Updating Lambda Functions
1. Modify Lambda code
2. Create new deployment package
3. Run `terraform apply` (auto-updates based on hash)

### Adding Athena Queries
1. Add query resource in analytics module
2. Run `terraform apply`

## Rollback Procedures

### Complete Rollback
```bash
# Destroy all resources
terraform destroy

# Confirm by typing 'yes'
```

### Partial Rollback
```bash
# Target specific module
terraform destroy -target=module.insights_api
```

### State Recovery
```bash
# If state is corrupted
terraform refresh
terraform plan

# Or restore from backup
aws s3 cp s3://terraform-state-bucket/backup/terraform.tfstate .
```

## Monitoring Deployment

### Check Terraform Logs
```bash
# Enable debug logging
export TF_LOG=DEBUG
terraform apply
```

### Monitor AWS CloudTrail
- Check for API errors
- Verify resource creation
- Review IAM access

### Cost Monitoring
```bash
# Check current costs
aws ce get-cost-and-usage \
  --time-period Start=2025-08-01,End=2025-08-31 \
  --granularity DAILY \
  --metrics "UnblendedCost" \
  --filter file://cost-filter.json
```

## Troubleshooting

### Common Deployment Issues

1. **Insufficient Permissions**
   ```bash
   # Verify IAM permissions
   aws sts get-caller-identity
   aws iam get-user
   ```

2. **Resource Limits**
   ```bash
   # Check service quotas
   aws service-quotas list-service-quotas --service-code s3
   ```

3. **Network Connectivity**
   ```bash
   # Test VPC endpoints
   aws ec2 describe-vpc-endpoints --filters Name=vpc-id,Values=vpc-xxxxx
   ```

4. **State Lock Issues**
   ```bash
   # Force unlock if needed
   terraform force-unlock <lock-id>
   ```

## Security Hardening

### Post-Deployment Security
1. Review security group rules
2. Enable AWS Config rules
3. Set up AWS Security Hub
4. Configure CloudTrail logging
5. Enable GuardDuty

### Compliance Checks
- Run AWS Config conformance packs
- Review encryption settings
- Audit IAM policies
- Check network isolation

## Maintenance

### Regular Tasks
- Review CloudWatch alarms
- Check S3 lifecycle policies
- Monitor Glue job performance
- Update Lambda functions
- Review cost optimization

### Backup Procedures
- Enable S3 versioning
- Backup Glue catalog
- Export Athena queries
- Save SageMaker notebooks
- Document configuration

## Support Contacts

- **AWS Support**: [GovCloud support portal]
- **Platform Team**: platform-team@odoss.gov
- **Security Team**: security@odoss.gov
- **On-Call**: +1-xxx-xxx-xxxx