# ODOSS Data Platform - Complete Lakehouse Implementation

## Overview

The ODOSS Data Platform is a comprehensive 5-layer lakehouse architecture designed for government benefits eligibility analysis. Built on AWS GovCloud, it provides secure, scalable, and AI-driven insights for benefits program administration.

## Architecture Layers

### Layer 1: Data Ingestion
- **Purpose**: Secure CSV/Excel file upload and processing
- **Components**:
  - S3 ingestion bucket with encryption
  - Lambda function for file processing
  - Automatic metadata extraction
  - File validation and quality checks

### Layer 2: Lakehouse Storage
- **Purpose**: Raw/Silver/Gold data zones with governance
- **Components**:
  - S3 buckets for each data zone
  - AWS Lake Formation for governance
  - Glue Data Catalog for metadata
  - Lifecycle policies for cost optimization

### Layer 3: Data Processing & ETL
- **Purpose**: Transform and enrich benefits data
- **Components**:
  - AWS Glue ETL jobs
  - Step Functions for orchestration
  - Glue Crawlers for schema discovery
  - Data quality validation

### Layer 4: Analytics
- **Purpose**: Interactive querying and analysis
- **Components**:
  - Amazon Athena for SQL queries
  - Pre-built named queries
  - Performance-optimized workgroups
  - Query result caching

### Layer 5: ML/AI Platform
- **Purpose**: Machine learning model development
- **Components**:
  - SageMaker Domain for ML workbench
  - Feature Store for ML features
  - Model Registry for versioning
  - Automated ML pipelines

### Layer 6: Insights & Visualization
- **Purpose**: APIs and enhanced analytics
- **Components**:
  - API Gateway for data access
  - Enhanced Jupyter notebooks
  - Lambda functions for real-time queries
  - Integration with existing services

## Infrastructure Components

### AWS Services Used
- **Storage**: S3, Lake Formation
- **Compute**: Lambda, Glue, ECS Fargate
- **Analytics**: Athena, QuickSight (optional)
- **ML/AI**: SageMaker, Feature Store
- **Orchestration**: Step Functions
- **API**: API Gateway, Lambda
- **Monitoring**: CloudWatch, X-Ray

### Security Features
- All data encrypted with KMS
- VPC endpoints for private connectivity
- IAM roles with least privilege
- Lake Formation for fine-grained access
- API keys for external access
- CloudTrail for audit logging

## Getting Started

### Prerequisites
1. AWS GovCloud account with appropriate permissions
2. Terraform installed (v1.0+)
3. AWS CLI configured with credentials
4. Python 3.9+ for notebooks

### Deployment Steps

1. **Set Environment Variables**
```bash
export AWS_PROFILE=odoss-dev
export AWS_REGION=us-gov-west-1
```

2. **Initialize Terraform**
```bash
cd infra/environments/odoss-dev
terraform init
```

3. **Plan Infrastructure Changes**
```bash
terraform plan -out=lakehouse.plan
```

4. **Apply Infrastructure**
```bash
terraform apply lakehouse.plan
```

5. **Verify Deployment**
```bash
# Check S3 buckets
aws s3 ls | grep odoss

# Check Glue catalog
aws glue get-databases --region us-gov-west-1

# Check Step Functions
aws stepfunctions list-state-machines --region us-gov-west-1
```

## Data Flow

1. **Upload**: CSV/Excel files uploaded to ingestion bucket
2. **Process**: Lambda validates and extracts metadata
3. **Catalog**: Glue Crawler discovers schema
4. **Transform**: Glue ETL cleans and enriches data
5. **Store**: Data organized in Raw → Silver → Gold zones
6. **Query**: Athena enables SQL analytics
7. **Model**: SageMaker trains ML models
8. **Serve**: API Gateway provides secure access

## Demo Notebooks

### 1. Data Ingestion Demo
- Location: `notebooks/demo/01_data_ingestion_demo.ipynb`
- Shows: File upload, processing, cataloging

### 2. Analytics Demo
- Location: `notebooks/demo/02_analytics_demo.ipynb`
- Shows: Athena queries, visualizations, insights

### 3. ML Model Demo
- Location: `notebooks/demo/03_ml_model_demo.ipynb`
- Shows: Feature engineering, model training, predictions

## API Usage

### Authentication
```bash
# Get API key from outputs
API_KEY=$(terraform output -raw api_key_value)
```

### Example Requests

**Get Eligibility by Recipient**
```bash
curl -X GET \
  "https://api-gateway-url/dev/eligibility?recipient_id=RCP000123" \
  -H "x-api-key: $API_KEY"
```

**Get Program Statistics**
```bash
curl -X GET \
  "https://api-gateway-url/dev/eligibility?program_name=SNAP" \
  -H "x-api-key: $API_KEY"
```

## Monitoring

### CloudWatch Dashboard
- URL: Available in terraform outputs
- Metrics: Data ingestion, ETL performance, API usage

### Alerts
- Lambda errors
- Glue job failures
- Step Functions failures
- API 5XX errors
- S3 bucket size warnings

### Cost Monitoring
- Budget alerts at 80% threshold
- Daily cost analysis
- Resource tagging for cost allocation

## Best Practices

### Data Ingestion
- Use consistent file naming conventions
- Include metadata in file uploads
- Validate data before processing
- Monitor Lambda execution times

### ETL Processing
- Partition data by date and program
- Use appropriate Glue worker types
- Enable job bookmarks for incremental processing
- Monitor data quality scores

### Analytics
- Use column projections in queries
- Leverage partitioning for performance
- Save frequently-used queries
- Monitor query costs

### ML Development
- Use Feature Store for feature reuse
- Version models in Model Registry
- Monitor model performance metrics
- Implement A/B testing for models

## Troubleshooting

### Common Issues

1. **Lambda Timeout**
   - Increase timeout in terraform
   - Check file sizes
   - Monitor CloudWatch logs

2. **Glue Job Failures**
   - Check IAM permissions
   - Verify S3 paths
   - Review job logs

3. **Athena Query Errors**
   - Verify table exists in catalog
   - Check data types
   - Review query syntax

4. **API Gateway 403**
   - Verify API key is correct
   - Check usage plan limits
   - Review resource policies

## Support

For issues or questions:
1. Check CloudWatch logs
2. Review terraform outputs
3. Consult AWS documentation
4. Contact platform administrators

## Next Steps

1. **Extend Analytics**
   - Add more Athena queries
   - Create QuickSight dashboards
   - Build real-time analytics

2. **Enhance ML Models**
   - Add more features
   - Implement ensemble models
   - Create prediction APIs

3. **Improve Governance**
   - Add data lineage tracking
   - Implement data quality rules
   - Create data dictionaries

## License

This project is part of the ODOSS government initiative and follows applicable government licensing requirements.