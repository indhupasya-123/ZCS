# ODOSS Data Platform - Claude Context

## Project Overview

This is the ODOSS (Office of Data Operations and Shared Services) Data Platform - a complete government benefits data processing system deployed on AWS GovCloud.

## Current State (July 31, 2025)

### Infrastructure: DEPLOYED ✅
- 148 AWS resources in GovCloud (us-gov-west-1)
- Account: 421777010850
- All 6 layers operational

### Data: OPERATIONAL ✅
- 1,500 benefit applications processed
- 50 county demographic records
- Tables cataloged in Glue

### ML Model: TRAINED ✅
- Random Forest classifier
- 91.7% accuracy
- Model artifacts in S3

### Analytics: WORKING ✅
- 10 Athena named queries
- Jupyter notebooks accessible
- < 3 second query performance

## Key Components

### Access Points
- **Jupyter**: http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com
- **API**: https://6g40602g0i.execute-api.us-gov-west-1.amazonaws.com/dev
- **SageMaker**: https://d-x9yuuqtc1lrm.studio.us-gov-west-1.sagemaker.aws

### S3 Buckets
- **Ingestion**: odoss-dev-data-ingestion
- **Raw**: odoss-dev-lakehouse-raw
- **Silver**: odoss-dev-lakehouse-silver
- **Gold**: odoss-dev-lakehouse-gold
- **ML**: odoss-dev-ml-artifacts

### Key Services
- **Database**: odoss-dev_benefits_catalog (note the underscore!)
- **Workgroup**: odoss-dev-analytics
- **Lambda**: odoss-dev-file-processor
- **Step Function**: odoss-dev-data-pipeline

## GovCloud Limitations Encountered

1. **AWS Budgets**: Not available → Use CloudWatch metrics
2. **SageMaker Feature Store**: Not available → Disabled
3. **SageMaker Instance Types**: Only "system" type for JupyterServer
4. **Lake Formation**: Limited support → Disabled
5. **API Gateway**: API_KEY auth issues → Use AWS_IAM
6. **VPC Endpoints**: Required for private subnet access

## Common Tasks

### Upload New Data
```bash
cd /Users/soaham/Code/aws/odoss-git-root
python scripts/data_generation/upload_to_s3.py
```

### Train ML Model
```bash
python scripts/ml/train_eligibility_model.py
```

### Run Analytics Queries
Use Athena console or Jupyter notebooks in `notebooks/demo/`

### Test API
```bash
python scripts/test_api.py
```

## Project Structure
```
/Users/soaham/Code/aws/odoss-git-root/
├── infra/                    # Terraform infrastructure
│   ├── environments/odoss-dev/
│   └── modules/             # 6 layer modules
├── scripts/                  # Operational scripts
│   ├── data_generation/     # Data creation
│   ├── analytics/           # Query creation
│   └── ml/                  # Model training
├── notebooks/demo/          # Jupyter demos
└── docs/                    # Documentation
```

## Important Files

### Infrastructure
- `infra/environments/odoss-dev/lakehouse.tf` - Main integration
- `infra/environments/odoss-dev/terraform.tfstate` - Current state

### Scripts
- `scripts/data_generation/generate_benefits_data.py` - Create test data
- `scripts/ml/train_eligibility_model.py` - Train ML model
- `scripts/analytics/create_athena_queries.py` - Setup queries

### Documentation
- `docs/lakehouse/IMPLEMENTATION_SUMMARY.md` - Complete history
- `docs/PLATFORM_DEMO_GUIDE.md` - Demo instructions
- `docs/OPERATIONALIZATION_SUMMARY.md` - What's working

## Known Issues

1. **Step Functions**: Timeout connecting in Lambda (endpoint issue)
2. **Lambda Permissions**: File processor can't write to raw bucket
3. **ML Lambda**: Needs dependency layer for scikit-learn

## Next Steps

1. Deploy ML Lambda with proper dependencies
2. Fix Step Functions connectivity
3. Create CloudWatch dashboards
4. Implement streaming data ingestion

## Commands to Remember

```bash
# AWS Profile
export AWS_PROFILE=odoss-dev
export AWS_REGION=us-gov-west-1

# Terraform
cd infra/environments/odoss-dev
terraform plan
terraform apply

# Check logs
aws logs tail /aws/lambda/odoss-dev-file-processor --since 5m

# List S3 files
aws s3 ls s3://odoss-dev-lakehouse-raw/data/ --recursive
```

## Success Metrics

- Data Pipeline: ✅ Working (manual trigger)
- ML Model: ✅ 91.7% accuracy achieved
- Analytics: ✅ 10 queries operational
- Demo Ready: ✅ Complete scenarios documented

---

Last Updated: July 31, 2025
Status: OPERATIONAL & DEMO-READY