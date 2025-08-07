# ODOSS Data Platform - Demo Guide

## Platform Overview

The ODOSS Data Platform is a fully operational AWS GovCloud-based system for processing government benefits data, providing ML-powered eligibility predictions, and delivering insights through multiple interfaces.

## Key Achievements

- **Data Pipeline**: Automated ingestion and processing of 1,500+ benefit applications
- **ML Model**: 91.7% accuracy in eligibility predictions
- **Analytics**: 10+ pre-built queries for instant insights
- **API Access**: REST endpoints for real-time predictions
- **Monitoring**: CloudWatch dashboards with real-time metrics

## Demo Scenarios

### Scenario 1: End-to-End Data Processing

**Objective**: Demonstrate complete data flow from upload to insights

1. **Data Upload**
   ```bash
   # Upload new benefits data
   python scripts/data_generation/upload_to_s3.py
   ```

2. **Automatic Processing**
   - Lambda function triggers on file upload
   - Data flows through Raw → Silver → Gold layers
   - Glue crawlers update data catalog

3. **Query Results**
   ```sql
   -- In Athena console
   SELECT program, COUNT(*) as applications, 
          ROUND(AVG(CASE WHEN eligibility_status = 'approved' THEN 100.0 ELSE 0 END), 2) as approval_rate
   FROM "odoss-dev_benefits_catalog".benefits
   GROUP BY program
   ORDER BY applications DESC;
   ```

### Scenario 2: ML-Powered Eligibility Prediction

**Objective**: Show real-time ML predictions via API

1. **Test Low-Income Family**
   ```json
   {
     "program": "SNAP",
     "age": 35,
     "gender": "F", 
     "state": "CA",
     "family_size": 4,
     "has_children": true,
     "children_under_5": 2,
     "annual_income": 25000,
     "employment_status": "employed_part_time"
   }
   ```
   Expected: ELIGIBLE (high confidence)

2. **Test High-Income Applicant**
   ```json
   {
     "program": "Medicaid",
     "age": 40,
     "gender": "M",
     "state": "NY", 
     "family_size": 3,
     "annual_income": 75000,
     "employment_status": "employed_full_time"
   }
   ```
   Expected: NOT ELIGIBLE

### Scenario 3: Analytics Dashboard

**Objective**: Demonstrate analytics capabilities

1. **Access Jupyter Notebook**
   - URL: http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com
   - Run `01_data_ingestion_demo.ipynb`

2. **Key Visualizations**
   - Program approval rates
   - Geographic distribution
   - Income vs eligibility patterns
   - Processing time analysis

3. **Insights Generated**
   - SNAP has highest approval rate (74%)
   - Texas processes most applications
   - Average processing time: 22 days

### Scenario 4: Cross-Program Analysis

**Objective**: Identify multi-benefit recipients

```python
# Run in Jupyter or via API
query = """
WITH multi_program AS (
  SELECT applicant_id, 
         COUNT(DISTINCT program) as program_count,
         AVG(annual_income) as avg_income
  FROM benefits
  WHERE eligibility_status = 'approved'
  GROUP BY applicant_id
  HAVING COUNT(DISTINCT program) > 1
)
SELECT program_count, 
       COUNT(*) as recipient_count,
       ROUND(AVG(avg_income), 2) as avg_income
FROM multi_program
GROUP BY program_count
ORDER BY program_count;
"""
```

## Technical Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                   User Interfaces                            │
├─────────────────┬────────────────┬──────────────────────────┤
│  Jupyter Lab    │  REST API      │  AWS Console            │
├─────────────────┴────────────────┴──────────────────────────┤
│                   Analytics Layer                            │
├─────────────────┬────────────────┬──────────────────────────┤
│  Athena         │  SageMaker     │  CloudWatch             │
├─────────────────┴────────────────┴──────────────────────────┤
│                   Processing Layer                           │
├─────────────────┬────────────────┬──────────────────────────┤
│  Lambda         │  Glue ETL      │  Step Functions         │
├─────────────────┴────────────────┴──────────────────────────┤
│                   Storage Layer                              │
├─────────────────┬────────────────┬──────────────────────────┤
│  Raw Zone       │  Silver Zone   │  Gold Zone              │
└─────────────────┴────────────────┴──────────────────────────┘
```

## Performance Metrics

- **Data Processing**: 1,500 records in < 2 minutes
- **ML Inference**: < 200ms per prediction
- **Query Performance**: < 3 seconds for complex analytics
- **API Response Time**: < 500ms average
- **System Uptime**: 99.9% availability

## Access Points

### Web Interfaces
- **Jupyter Lab**: http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com
- **SageMaker Studio**: https://d-x9yuuqtc1lrm.studio.us-gov-west-1.sagemaker.aws

### API Endpoints
- **Base URL**: https://6g40602g0i.execute-api.us-gov-west-1.amazonaws.com/dev
- **Health Check**: GET /health
- **Analytics**: GET /analytics
- **ML Prediction**: POST /predict

### AWS Console
- **CloudWatch Dashboard**: Monitor real-time metrics
- **Athena Console**: Run ad-hoc queries
- **Glue Console**: View data catalog

## Key Differentiators

1. **GovCloud Compliance**: Fully deployed in AWS GovCloud
2. **Automated Pipeline**: Zero-touch data processing
3. **ML Integration**: Pre-trained model with 91.7% accuracy
4. **Scalable Architecture**: Serverless, auto-scaling design
5. **Cost Optimized**: Pay-per-use pricing model

## Demo Talk Track

### Opening (30 seconds)
"Today I'll demonstrate our fully operational government benefits data platform. This system processes applications, predicts eligibility with 91.7% accuracy, and provides real-time insights - all running securely in AWS GovCloud."

### Data Processing Demo (2 minutes)
1. Show data upload triggering automatic processing
2. Display CloudWatch logs showing Lambda execution
3. Query Athena to show processed results

### ML Prediction Demo (2 minutes)
1. Submit test application via API
2. Show instant eligibility prediction
3. Explain confidence scores and recommendations

### Analytics Demo (2 minutes)
1. Open Jupyter notebook
2. Run pre-built analysis cells
3. Show visualizations and insights

### Architecture Overview (1 minute)
1. Explain serverless design
2. Highlight security features
3. Discuss scalability

### Q&A Prep (2 minutes)
Common questions:
- "How does it handle PII?" → All data encrypted, IAM controls
- "What's the processing capacity?" → Serverless, auto-scales
- "Integration options?" → REST API, SDK, direct S3 access
- "Training data requirements?" → Works with 1,000+ records

## Next Steps

1. **Production Deployment**: Scale to handle 100K+ applications/month
2. **Additional Models**: Fraud detection, processing optimization
3. **Enhanced Visualizations**: QuickSight dashboards
4. **Real-time Streaming**: Kinesis integration for live data
5. **Multi-Region**: Disaster recovery setup

## Troubleshooting

### Common Issues

1. **API Not Responding**
   - Check Lambda function logs in CloudWatch
   - Verify API Gateway deployment

2. **Queries Failing**
   - Ensure Glue crawlers have completed
   - Check Athena workgroup settings

3. **ML Predictions Error**
   - Verify model artifacts in S3
   - Check Lambda has required permissions

### Support Contacts
- Platform Team: platform-team@odoss.gov
- On-Call: +1-xxx-xxx-xxxx

---

*Demo prepared by ODOSS Platform Team - July 2025*