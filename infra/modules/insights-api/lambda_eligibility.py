import json
import boto3
import os
import time
from decimal import Decimal

# Initialize AWS clients
athena_client = boto3.client('athena')
s3_client = boto3.client('s3')

# Environment variables
ATHENA_WORKGROUP = os.environ.get('ATHENA_WORKGROUP', 'primary')
DATABASE_NAME = os.environ.get('DATABASE_NAME', 'odoss_benefits_catalog')
RESULTS_BUCKET = os.environ.get('RESULTS_BUCKET', 'odoss-athena-results')

def lambda_handler(event, context):
    """
    Handle API requests for benefits eligibility data
    """
    
    try:
        # Parse request parameters
        query_params = event.get('queryStringParameters', {}) or {}
        recipient_id = query_params.get('recipient_id')
        program_name = query_params.get('program_name')
        limit = int(query_params.get('limit', 100))
        
        # Build and execute query
        if recipient_id:
            query_result = get_recipient_eligibility(recipient_id)
        elif program_name:
            query_result = get_program_statistics(program_name)
        else:
            query_result = get_eligibility_summary(limit)
        
        # Return successful response
        return {
            'statusCode': 200,
            'headers': {
                'Content-Type': 'application/json',
                'Access-Control-Allow-Origin': '*'
            },
            'body': json.dumps(query_result, cls=DecimalEncoder)
        }
        
    except Exception as e:
        print(f"Error: {str(e)}")
        return {
            'statusCode': 500,
            'headers': {
                'Content-Type': 'application/json',
                'Access-Control-Allow-Origin': '*'
            },
            'body': json.dumps({
                'error': 'Internal server error',
                'message': str(e)
            })
        }

def get_recipient_eligibility(recipient_id):
    """Get eligibility information for a specific recipient"""
    
    query = f"""
    SELECT 
        recipient_id,
        program_name,
        eligibility_status,
        processing_date,
        data_quality_score
    FROM silver_benefits_data
    WHERE recipient_id = '{recipient_id}'
    ORDER BY processing_date DESC
    """
    
    results = execute_athena_query(query)
    
    return {
        'recipient_id': recipient_id,
        'eligibility_records': results,
        'total_programs': len(results)
    }

def get_program_statistics(program_name):
    """Get statistics for a specific program"""
    
    query = f"""
    WITH program_stats AS (
        SELECT 
            eligibility_status,
            COUNT(*) as count,
            AVG(data_quality_score) as avg_quality
        FROM silver_benefits_data
        WHERE program_name = '{program_name}'
          AND processing_date >= current_date - interval '30' day
        GROUP BY eligibility_status
    )
    SELECT 
        eligibility_status,
        count,
        ROUND(avg_quality, 3) as avg_quality_score
    FROM program_stats
    """
    
    results = execute_athena_query(query)
    
    # Calculate summary statistics
    total_count = sum(r['count'] for r in results)
    eligible_count = sum(r['count'] for r in results if r['eligibility_status'] == 'ELIGIBLE')
    
    return {
        'program_name': program_name,
        'total_recipients': total_count,
        'eligible_recipients': eligible_count,
        'eligibility_rate': round(eligible_count / total_count * 100, 2) if total_count > 0 else 0,
        'status_breakdown': results
    }

def get_eligibility_summary(limit):
    """Get overall eligibility summary"""
    
    query = f"""
    SELECT 
        program_name,
        COUNT(DISTINCT recipient_id) as total_recipients,
        SUM(CASE WHEN eligibility_status = 'ELIGIBLE' THEN 1 ELSE 0 END) as eligible_count,
        ROUND(100.0 * SUM(CASE WHEN eligibility_status = 'ELIGIBLE' THEN 1 ELSE 0 END) / COUNT(*), 2) as eligibility_rate
    FROM silver_benefits_data
    WHERE processing_date = (SELECT MAX(processing_date) FROM silver_benefits_data)
    GROUP BY program_name
    ORDER BY total_recipients DESC
    LIMIT {limit}
    """
    
    results = execute_athena_query(query)
    
    return {
        'summary': results,
        'query_date': time.strftime('%Y-%m-%d'),
        'programs_count': len(results)
    }

def execute_athena_query(query):
    """Execute Athena query and return results"""
    
    # Start query execution
    response = athena_client.start_query_execution(
        QueryString=query,
        QueryExecutionContext={
            'Database': DATABASE_NAME
        },
        WorkGroup=ATHENA_WORKGROUP,
        ResultConfiguration={
            'OutputLocation': f's3://{RESULTS_BUCKET}/api-queries/'
        }
    )
    
    query_execution_id = response['QueryExecutionId']
    
    # Wait for query to complete
    max_attempts = 30
    for attempt in range(max_attempts):
        query_status = athena_client.get_query_execution(
            QueryExecutionId=query_execution_id
        )
        
        status = query_status['QueryExecution']['Status']['State']
        
        if status == 'SUCCEEDED':
            break
        elif status in ['FAILED', 'CANCELLED']:
            raise Exception(f"Query failed with status: {status}")
        
        time.sleep(1)
    
    # Get query results
    results = []
    paginator = athena_client.get_paginator('get_query_results')
    
    for page in paginator.paginate(QueryExecutionId=query_execution_id):
        rows = page['ResultSet']['Rows']
        
        # Skip header row
        if not results and rows:
            headers = [col['VarCharValue'] for col in rows[0]['Data']]
            rows = rows[1:]
        
        for row in rows:
            result_dict = {}
            for i, col in enumerate(row['Data']):
                col_name = headers[i]
                col_value = col.get('VarCharValue', '')
                
                # Try to convert to appropriate type
                try:
                    if '.' in col_value:
                        result_dict[col_name] = float(col_value)
                    else:
                        result_dict[col_name] = int(col_value)
                except:
                    result_dict[col_name] = col_value
            
            results.append(result_dict)
    
    return results

class DecimalEncoder(json.JSONEncoder):
    """Helper class to convert Decimal to float for JSON serialization"""
    def default(self, o):
        if isinstance(o, Decimal):
            return float(o)
        return super(DecimalEncoder, self).default(o)