#!/usr/bin/env python3
"""
Create and save Athena queries for benefits analytics.
"""

import boto3
import logging
from typing import Dict, List

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Initialize Athena client
session = boto3.Session(profile_name='odoss-dev')
athena_client = session.client('athena', region_name='us-gov-west-1')

# Query definitions
QUERIES = {
    "benefits_approval_rate": {
        "name": "Benefits Approval Rate by Program",
        "description": "Calculate approval rates for each benefit program",
        "query": """
SELECT 
    program,
    COUNT(*) as total_applications,
    SUM(CASE WHEN eligibility_status = 'approved' THEN 1 ELSE 0 END) as approved_count,
    ROUND(100.0 * SUM(CASE WHEN eligibility_status = 'approved' THEN 1 ELSE 0 END) / COUNT(*), 2) as approval_rate
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY program
ORDER BY approval_rate DESC
        """
    },
    
    "geographic_distribution": {
        "name": "Applications by State",
        "description": "Geographic distribution of benefit applications",
        "query": """
SELECT 
    state,
    COUNT(*) as total_applications,
    COUNT(DISTINCT applicant_id) as unique_applicants,
    SUM(CASE WHEN eligibility_status = 'approved' THEN 1 ELSE 0 END) as approved_applications,
    ROUND(AVG(annual_income), 2) as avg_income
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY state
ORDER BY total_applications DESC
        """
    },
    
    "income_analysis": {
        "name": "Income vs Eligibility Analysis",
        "description": "Analyze relationship between income and eligibility",
        "query": """
SELECT 
    program,
    eligibility_status,
    CASE 
        WHEN annual_income < 20000 THEN 'Under 20K'
        WHEN annual_income < 40000 THEN '20K-40K'
        WHEN annual_income < 60000 THEN '40K-60K'
        ELSE 'Over 60K'
    END as income_bracket,
    COUNT(*) as application_count,
    ROUND(AVG(family_size), 1) as avg_family_size
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY program, eligibility_status, 3
ORDER BY program, income_bracket
        """
    },
    
    "processing_time_analysis": {
        "name": "Processing Time by Program",
        "description": "Average processing time for each benefit program",
        "query": """
SELECT 
    program,
    AVG(processing_days) as avg_processing_days,
    MIN(processing_days) as min_days,
    MAX(processing_days) as max_days,
    APPROX_PERCENTILE(processing_days, 0.5) as median_days,
    COUNT(*) as total_processed
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY program
ORDER BY avg_processing_days
        """
    },
    
    "denial_reasons": {
        "name": "Top Denial Reasons",
        "description": "Most common reasons for benefit denials",
        "query": """
SELECT 
    program,
    denial_reason,
    COUNT(*) as denial_count,
    ROUND(AVG(annual_income), 2) as avg_denied_income
FROM "odoss-dev_benefits_catalog".benefits
WHERE eligibility_status = 'denied'
    AND denial_reason != ''
GROUP BY program, denial_reason
ORDER BY denial_count DESC
        """
    },
    
    "multi_benefit_applicants": {
        "name": "Multi-Benefit Applicants",
        "description": "Applicants applying for multiple programs",
        "query": """
WITH applicant_programs AS (
    SELECT 
        applicant_id,
        COUNT(DISTINCT program) as program_count,
        ARRAY_AGG(DISTINCT program) as programs_applied,
        AVG(annual_income) as avg_income,
        MAX(family_size) as family_size
    FROM "odoss-dev_benefits_catalog".benefits
    GROUP BY applicant_id
)
SELECT 
    program_count,
    COUNT(*) as applicant_count,
    ROUND(AVG(avg_income), 2) as avg_income,
    ROUND(AVG(family_size), 1) as avg_family_size
FROM applicant_programs
WHERE program_count > 1
GROUP BY program_count
ORDER BY program_count
        """
    },
    
    "veteran_analysis": {
        "name": "Veteran Benefit Applications",
        "description": "Analysis of veteran applications across programs",
        "query": """
SELECT 
    program,
    SUM(CASE WHEN is_veteran = true THEN 1 ELSE 0 END) as veteran_applications,
    COUNT(*) as total_applications,
    ROUND(100.0 * SUM(CASE WHEN is_veteran = true THEN 1 ELSE 0 END) / COUNT(*), 2) as veteran_percentage,
    SUM(CASE WHEN is_veteran = true AND eligibility_status = 'approved' THEN 1 ELSE 0 END) as veteran_approved
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY program
ORDER BY veteran_percentage DESC
        """
    },
    
    "demographic_insights": {
        "name": "County Demographics Summary",
        "description": "Key demographic indicators by county",
        "query": """
SELECT 
    state,
    county,
    population,
    poverty_rate,
    unemployment_rate,
    households_receiving_snap,
    households_receiving_medicaid,
    median_household_income
FROM "odoss-dev_benefits_catalog".demographics
WHERE poverty_rate > 15
ORDER BY poverty_rate DESC
        """
    },
    
    "cross_program_eligibility": {
        "name": "Cross-Program Eligibility Patterns",
        "description": "Identify common eligibility patterns across programs",
        "query": """
WITH applicant_eligibility AS (
    SELECT 
        applicant_id,
        SUM(CASE WHEN program = 'SNAP' AND eligibility_status = 'approved' THEN 1 ELSE 0 END) as snap_approved,
        SUM(CASE WHEN program = 'Medicaid' AND eligibility_status = 'approved' THEN 1 ELSE 0 END) as medicaid_approved,
        SUM(CASE WHEN program = 'Housing' AND eligibility_status = 'approved' THEN 1 ELSE 0 END) as housing_approved,
        SUM(CASE WHEN program = 'TANF' AND eligibility_status = 'approved' THEN 1 ELSE 0 END) as tanf_approved,
        AVG(annual_income) as avg_income,
        MAX(family_size) as family_size
    FROM "odoss-dev_benefits_catalog".benefits
    GROUP BY applicant_id
)
SELECT 
    CASE 
        WHEN snap_approved > 0 AND medicaid_approved > 0 THEN 'SNAP + Medicaid'
        WHEN snap_approved > 0 AND housing_approved > 0 THEN 'SNAP + Housing'
        WHEN medicaid_approved > 0 AND housing_approved > 0 THEN 'Medicaid + Housing'
        WHEN snap_approved > 0 THEN 'SNAP Only'
        WHEN medicaid_approved > 0 THEN 'Medicaid Only'
        ELSE 'Other'
    END as benefit_combination,
    COUNT(*) as applicant_count,
    ROUND(AVG(avg_income), 2) as avg_income,
    ROUND(AVG(family_size), 1) as avg_family_size
FROM applicant_eligibility
GROUP BY 1
ORDER BY applicant_count DESC
        """
    },
    
    "monthly_trends": {
        "name": "Monthly Application Trends",
        "description": "Application trends over time",
        "query": """
SELECT 
    DATE_TRUNC('month', CAST(application_date AS DATE)) as month,
    program,
    COUNT(*) as applications,
    SUM(CASE WHEN eligibility_status = 'approved' THEN 1 ELSE 0 END) as approvals,
    ROUND(AVG(processing_days), 1) as avg_processing_time
FROM "odoss-dev_benefits_catalog".benefits
GROUP BY 1, 2
ORDER BY month DESC, program
        """
    }
}

def create_named_query(query_name: str, query_info: Dict) -> str:
    """Create a named query in Athena"""
    try:
        response = athena_client.create_named_query(
            Name=query_info['name'],
            Description=query_info['description'],
            Database='odoss-dev_benefits_catalog',
            QueryString=query_info['query'].strip(),
            WorkGroup='odoss-dev-analytics'
        )
        
        query_id = response['NamedQueryId']
        logger.info(f"Created query '{query_info['name']}' with ID: {query_id}")
        return query_id
        
    except Exception as e:
        logger.error(f"Failed to create query '{query_name}': {str(e)}")
        return None

def test_query(query_string: str, database: str = 'odoss-dev_benefits_catalog') -> bool:
    """Test a query by running it with LIMIT 1"""
    test_query = f"{query_string.rstrip(';')} LIMIT 1"
    
    try:
        response = athena_client.start_query_execution(
            QueryString=test_query,
            QueryExecutionContext={'Database': database},
            WorkGroup='odoss-dev-analytics'
        )
        
        execution_id = response['QueryExecutionId']
        logger.info(f"Testing query with execution ID: {execution_id}")
        
        # Wait for query to complete
        import time
        max_wait = 30
        for i in range(max_wait):
            result = athena_client.get_query_execution(QueryExecutionId=execution_id)
            status = result['QueryExecution']['Status']['State']
            
            if status in ['SUCCEEDED', 'FAILED', 'CANCELLED']:
                break
            time.sleep(1)
        
        if status == 'SUCCEEDED':
            logger.info("Query test passed")
            return True
        else:
            logger.error(f"Query test failed with status: {status}")
            if 'StateChangeReason' in result['QueryExecution']['Status']:
                logger.error(f"Reason: {result['QueryExecution']['Status']['StateChangeReason']}")
            return False
            
    except Exception as e:
        logger.error(f"Error testing query: {str(e)}")
        return False

def main():
    """Main execution function"""
    logger.info("Creating Athena named queries for benefits analytics")
    
    created_queries = []
    failed_queries = []
    
    for query_name, query_info in QUERIES.items():
        logger.info(f"\nProcessing query: {query_name}")
        
        # Test query first
        if test_query(query_info['query']):
            query_id = create_named_query(query_name, query_info)
            if query_id:
                created_queries.append({
                    'name': query_info['name'],
                    'id': query_id
                })
            else:
                failed_queries.append(query_name)
        else:
            logger.error(f"Query validation failed for: {query_name}")
            failed_queries.append(query_name)
    
    # Summary
    logger.info("\n" + "="*50)
    logger.info("QUERY CREATION SUMMARY")
    logger.info("="*50)
    logger.info(f"Successfully created: {len(created_queries)} queries")
    logger.info(f"Failed: {len(failed_queries)} queries")
    
    if created_queries:
        logger.info("\nCreated queries:")
        for query in created_queries:
            logger.info(f"  - {query['name']} (ID: {query['id']})")
    
    if failed_queries:
        logger.info("\nFailed queries:")
        for query in failed_queries:
            logger.info(f"  - {query}")

if __name__ == "__main__":
    main()