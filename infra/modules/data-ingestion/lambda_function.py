import json
import boto3
import logging
import os
from datetime import datetime
from urllib.parse import unquote_plus

# Initialize logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Initialize AWS clients
s3_client = boto3.client('s3')
# For GovCloud, need to specify the correct endpoint
stepfunctions_client = boto3.client('stepfunctions', region_name='us-gov-west-1')

# Environment variables
STEP_FUNCTION_ARN = os.environ.get('STEP_FUNCTION_ARN', '')
GLUE_DATABASE = os.environ.get('GLUE_DATABASE', 'odoss-dev_benefits_catalog')
RAW_BUCKET = os.environ.get('RAW_BUCKET', '')
SILVER_BUCKET = os.environ.get('SILVER_BUCKET', '')
GOLD_BUCKET = os.environ.get('GOLD_BUCKET', '')

def lambda_handler(event, context):
    """
    Process S3 event notifications and trigger ETL workflow
    """
    logger.info(f"Received event: {json.dumps(event)}")
    
    try:
        # Process each S3 event record
        for record in event.get('Records', []):
            # Extract S3 event details
            s3_event = record.get('s3', {})
            bucket_name = s3_event.get('bucket', {}).get('name')
            object_key = unquote_plus(s3_event.get('object', {}).get('key'))
            object_size = s3_event.get('object', {}).get('size', 0)
            
            logger.info(f"Processing file: s3://{bucket_name}/{object_key} (size: {object_size} bytes)")
            
            # Get object metadata
            try:
                response = s3_client.head_object(Bucket=bucket_name, Key=object_key)
                metadata = response.get('Metadata', {})
                data_type = metadata.get('data-type', 'unknown')
                source = metadata.get('source', 'unknown')
                
                logger.info(f"File metadata - Type: {data_type}, Source: {source}")
            except Exception as e:
                logger.warning(f"Could not retrieve metadata: {str(e)}")
                # Infer data type from filename
                if 'demographic' in object_key.lower():
                    data_type = 'demographics'
                elif 'benefit' in object_key.lower() or 'application' in object_key.lower():
                    data_type = 'benefits'
                else:
                    data_type = 'unknown'
            
            # Prepare Step Functions input
            step_function_input = {
                "source_bucket": bucket_name,
                "source_key": object_key,
                "object_size": object_size,
                "data_type": data_type,
                "processing_timestamp": datetime.utcnow().isoformat(),
                "raw_bucket": RAW_BUCKET or bucket_name,
                "silver_bucket": SILVER_BUCKET,
                "gold_bucket": GOLD_BUCKET,
                "glue_database": GLUE_DATABASE,
                "file_name": os.path.basename(object_key)
            }
            
            # For now, skip Step Functions and just copy to raw bucket
            logger.info("Skipping Step Functions execution - copying directly to raw bucket")
            
            # Copy to raw bucket
            if RAW_BUCKET and bucket_name != RAW_BUCKET:
                try:
                    raw_key = f"data/{data_type}/{datetime.utcnow().strftime('%Y/%m/%d')}/{os.path.basename(object_key)}"
                    copy_source = {'Bucket': bucket_name, 'Key': object_key}
                    
                    s3_client.copy_object(
                        CopySource=copy_source,
                        Bucket=RAW_BUCKET,
                        Key=raw_key,
                        Metadata=metadata,
                        MetadataDirective='REPLACE'
                    )
                    
                    logger.info(f"Copied file to raw bucket: s3://{RAW_BUCKET}/{raw_key}")
                except Exception as e:
                    logger.error(f"Failed to copy to raw bucket: {str(e)}")
        
        return {
            'statusCode': 200,
            'body': json.dumps({
                'message': 'Files processed successfully',
                'processed_count': len(event.get('Records', []))
            })
        }
        
    except Exception as e:
        logger.error(f"Error processing S3 events: {str(e)}")
        return {
            'statusCode': 500,
            'body': json.dumps({
                'message': 'Error processing files',
                'error': str(e)
            })
        }