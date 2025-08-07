#!/usr/bin/env python3
"""
Upload generated data files to S3 buckets with proper error handling and validation.
Triggers the data processing pipeline through S3 events.
"""

import boto3
import logging
import sys
from pathlib import Path
from typing import List, Optional
import time
from botocore.exceptions import ClientError, NoCredentialsError

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# S3 bucket configuration
S3_BUCKETS = {
    'raw': 'odoss-dev-lakehouse-raw',
    'scripts': 'odoss-dev-glue-scripts',
    'ingestion': 'odoss-dev-data-ingestion'
}

# File patterns to upload
DATA_PATTERNS = {
    'benefits': 'data/generated/benefits/*.csv',
    'demographics': 'data/generated/demographics/*.csv'
}

class S3Uploader:
    """Handles S3 upload operations with retry logic"""
    
    def __init__(self, profile_name: str = 'odoss-dev', region: str = 'us-gov-west-1'):
        """Initialize S3 client with specified profile"""
        try:
            session = boto3.Session(profile_name=profile_name)
            self.s3_client = session.client('s3', region_name=region)
            self.region = region
            logger.info(f"Initialized S3 client with profile '{profile_name}' in region '{region}'")
        except NoCredentialsError:
            logger.error("AWS credentials not found. Please configure your AWS profile.")
            sys.exit(1)
        except Exception as e:
            logger.error(f"Failed to initialize S3 client: {str(e)}")
            sys.exit(1)
    
    def verify_bucket_exists(self, bucket_name: str) -> bool:
        """Verify that the S3 bucket exists and is accessible"""
        try:
            self.s3_client.head_bucket(Bucket=bucket_name)
            logger.info(f"Verified bucket exists: {bucket_name}")
            return True
        except ClientError as e:
            error_code = e.response['Error']['Code']
            if error_code == '404':
                logger.error(f"Bucket not found: {bucket_name}")
            elif error_code == '403':
                logger.error(f"Access denied to bucket: {bucket_name}")
            else:
                logger.error(f"Error accessing bucket {bucket_name}: {str(e)}")
            return False
    
    def upload_file(self, file_path: Path, bucket_name: str, s3_key: str, 
                   max_retries: int = 3) -> bool:
        """Upload a single file to S3 with retry logic"""
        if not file_path.exists():
            logger.error(f"File not found: {file_path}")
            return False
        
        for attempt in range(max_retries):
            try:
                # Calculate file size for progress tracking
                file_size = file_path.stat().st_size
                logger.info(f"Uploading {file_path.name} ({file_size:,} bytes) to s3://{bucket_name}/{s3_key}")
                
                # Upload with metadata
                metadata = {
                    'upload-timestamp': str(int(time.time())),
                    'source-file': file_path.name,
                    'data-type': 'benefits' if 'benefits' in str(file_path) else 'demographics'
                }
                
                self.s3_client.upload_file(
                    str(file_path),
                    bucket_name,
                    s3_key,
                    ExtraArgs={'Metadata': metadata}
                )
                
                # Verify upload
                response = self.s3_client.head_object(Bucket=bucket_name, Key=s3_key)
                uploaded_size = response['ContentLength']
                
                if uploaded_size == file_size:
                    logger.info(f"Successfully uploaded: s3://{bucket_name}/{s3_key}")
                    return True
                else:
                    logger.warning(f"Size mismatch after upload. Expected: {file_size}, Got: {uploaded_size}")
                    
            except ClientError as e:
                logger.error(f"Attempt {attempt + 1}/{max_retries} failed: {str(e)}")
                if attempt < max_retries - 1:
                    time.sleep(2 ** attempt)  # Exponential backoff
                else:
                    logger.error(f"Failed to upload {file_path} after {max_retries} attempts")
                    return False
            except Exception as e:
                logger.error(f"Unexpected error uploading {file_path}: {str(e)}")
                return False
        
        return False
    
    def upload_directory(self, local_dir: Path, bucket_name: str, 
                        s3_prefix: str = '', file_pattern: str = '*.csv') -> dict:
        """Upload all files matching pattern from a directory"""
        if not local_dir.exists():
            logger.error(f"Directory not found: {local_dir}")
            return {'success': 0, 'failed': 0, 'files': []}
        
        results = {'success': 0, 'failed': 0, 'files': []}
        
        # Find all matching files
        files = list(local_dir.glob(file_pattern))
        logger.info(f"Found {len(files)} files matching pattern '{file_pattern}' in {local_dir}")
        
        for file_path in files:
            # Construct S3 key
            relative_path = file_path.relative_to(local_dir)
            s3_key = f"{s3_prefix}/{relative_path}" if s3_prefix else str(relative_path)
            
            # Upload file
            if self.upload_file(file_path, bucket_name, s3_key):
                results['success'] += 1
                results['files'].append({
                    'local': str(file_path),
                    's3': f"s3://{bucket_name}/{s3_key}"
                })
            else:
                results['failed'] += 1
        
        return results
    
    def list_bucket_contents(self, bucket_name: str, prefix: str = '') -> List[dict]:
        """List contents of S3 bucket with given prefix"""
        try:
            response = self.s3_client.list_objects_v2(
                Bucket=bucket_name,
                Prefix=prefix,
                MaxKeys=100
            )
            
            if 'Contents' not in response:
                return []
            
            objects = []
            for obj in response['Contents']:
                objects.append({
                    'key': obj['Key'],
                    'size': obj['Size'],
                    'last_modified': obj['LastModified'].isoformat()
                })
            
            return objects
        except ClientError as e:
            logger.error(f"Error listing bucket contents: {str(e)}")
            return []

def upload_generated_data(uploader: S3Uploader) -> dict:
    """Upload all generated data files to appropriate S3 buckets"""
    overall_results = {
        'benefits': {'success': 0, 'failed': 0},
        'demographics': {'success': 0, 'failed': 0},
        'total_files': 0,
        'total_success': 0,
        'total_failed': 0
    }
    
    # Upload benefits data
    benefits_dir = Path('/Users/soaham/Code/aws/odoss-git-root/data/generated/benefits')
    if benefits_dir.exists():
        logger.info("\nUploading benefits data...")
        results = uploader.upload_directory(
            benefits_dir,
            S3_BUCKETS['ingestion'],
            'benefits/incoming',
            '*.csv'
        )
        overall_results['benefits'] = results
        overall_results['total_success'] += results['success']
        overall_results['total_failed'] += results['failed']
    
    # Upload demographics data
    demographics_dir = Path('/Users/soaham/Code/aws/odoss-git-root/data/generated/demographics')
    if demographics_dir.exists():
        logger.info("\nUploading demographics data...")
        results = uploader.upload_directory(
            demographics_dir,
            S3_BUCKETS['ingestion'],
            'demographics/incoming',
            '*.csv'
        )
        overall_results['demographics'] = results
        overall_results['total_success'] += results['success']
        overall_results['total_failed'] += results['failed']
    
    overall_results['total_files'] = (
        overall_results['total_success'] + overall_results['total_failed']
    )
    
    return overall_results

def verify_pipeline_trigger(uploader: S3Uploader) -> bool:
    """Verify that uploaded files will trigger the pipeline"""
    logger.info("\nVerifying pipeline trigger configuration...")
    
    # List recently uploaded files
    recent_files = uploader.list_bucket_contents(
        S3_BUCKETS['ingestion'],
        'benefits/incoming'
    )
    
    if recent_files:
        logger.info(f"Found {len(recent_files)} files in trigger path")
        for file_info in recent_files[:5]:  # Show first 5
            logger.info(f"  - {file_info['key']} ({file_info['size']:,} bytes)")
        return True
    else:
        logger.warning("No files found in trigger path")
        return False

def main():
    """Main execution function"""
    logger.info("Starting S3 upload process for generated data")
    
    # Initialize uploader
    uploader = S3Uploader(profile_name='odoss-dev', region='us-gov-west-1')
    
    # Verify buckets exist
    for bucket_type, bucket_name in S3_BUCKETS.items():
        if not uploader.verify_bucket_exists(bucket_name):
            logger.error(f"Cannot access required bucket: {bucket_name}")
            sys.exit(1)
    
    # Upload generated data
    results = upload_generated_data(uploader)
    
    # Print summary
    logger.info("\n" + "="*50)
    logger.info("UPLOAD SUMMARY")
    logger.info("="*50)
    logger.info(f"Total files processed: {results['total_files']}")
    logger.info(f"Successfully uploaded: {results['total_success']}")
    logger.info(f"Failed uploads: {results['total_failed']}")
    
    logger.info("\nDetailed Results:")
    logger.info(f"  Benefits data: {results['benefits']['success']} success, {results['benefits']['failed']} failed")
    logger.info(f"  Demographics data: {results['demographics']['success']} success, {results['demographics']['failed']} failed")
    
    # Verify pipeline trigger
    if verify_pipeline_trigger(uploader):
        logger.info("\nPipeline trigger verification: PASSED")
        logger.info("Uploaded files should trigger the Lambda processing function")
    else:
        logger.warning("\nPipeline trigger verification: WARNING")
        logger.warning("Could not verify files in trigger path")
    
    # Exit with appropriate code
    if results['total_failed'] > 0:
        logger.error(f"\nUpload completed with {results['total_failed']} failures")
        sys.exit(1)
    else:
        logger.info("\nAll uploads completed successfully!")
        sys.exit(0)

if __name__ == "__main__":
    main()