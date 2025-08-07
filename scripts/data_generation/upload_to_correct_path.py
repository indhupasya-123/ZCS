#!/usr/bin/env python3
"""
Upload files to the correct S3 path that triggers Lambda processing.
"""

import boto3
import logging
from pathlib import Path

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

def main():
    # Initialize S3 client
    session = boto3.Session(profile_name='odoss-dev')
    s3_client = session.client('s3', region_name='us-gov-west-1')
    
    bucket_name = 'odoss-dev-data-ingestion'
    
    # Upload benefits data
    benefits_files = list(Path('/Users/soaham/Code/aws/odoss-git-root/data/generated/benefits').glob('*.csv'))
    
    for file_path in benefits_files:
        if 'complete' in file_path.name:
            # Upload the complete file to trigger processing
            s3_key = f"raw/{file_path.name}"
            logger.info(f"Uploading {file_path.name} to s3://{bucket_name}/{s3_key}")
            s3_client.upload_file(
                str(file_path),
                bucket_name,
                s3_key,
                ExtraArgs={
                    'Metadata': {
                        'data-type': 'benefits',
                        'source': 'odoss-data-generation'
                    }
                }
            )
            logger.info(f"Successfully uploaded to trigger path: {s3_key}")
    
    # Upload demographics data
    demo_file = Path('/Users/soaham/Code/aws/odoss-git-root/data/generated/demographics/county_demographics.csv')
    if demo_file.exists():
        s3_key = f"raw/{demo_file.name}"
        logger.info(f"Uploading {demo_file.name} to s3://{bucket_name}/{s3_key}")
        s3_client.upload_file(
            str(demo_file),
            bucket_name,
            s3_key,
            ExtraArgs={
                'Metadata': {
                    'data-type': 'demographics',
                    'source': 'odoss-data-generation'
                }
            }
        )
        logger.info(f"Successfully uploaded to trigger path: {s3_key}")
    
    logger.info("\nFiles uploaded to Lambda trigger path. Check CloudWatch logs for processing status.")

if __name__ == "__main__":
    main()