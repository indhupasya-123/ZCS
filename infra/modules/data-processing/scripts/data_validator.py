import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.sql import SparkSession
from pyspark.sql.functions import *
from pyspark.sql.types import *
import logging

# Set up logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Get job parameters
args = getResolvedOptions(sys.argv, [
    'JOB_NAME',
    'source_bucket',
    'source_key',
    'data_type',
    'raw_bucket'
])

# Initialize Spark and Glue contexts
sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args['JOB_NAME'], args)

logger.info(f"Starting data validation for file: s3://{args['source_bucket']}/{args['source_key']}")
logger.info(f"Data type: {args['data_type']}")

try:
    # Read source data
    source_path = f"s3://{args['source_bucket']}/{args['source_key']}"
    
    # Read CSV file
    df = spark.read.option("header", "true") \
        .option("inferSchema", "true") \
        .csv(source_path)
    
    # Log basic statistics
    record_count = df.count()
    column_count = len(df.columns)
    logger.info(f"Loaded {record_count} records with {column_count} columns")
    logger.info(f"Columns: {', '.join(df.columns)}")
    
    # Data quality checks
    validation_results = {
        'total_records': record_count,
        'total_columns': column_count,
        'null_counts': {},
        'validation_passed': True
    }
    
    # Check for null values in each column
    for col in df.columns:
        null_count = df.filter(col(col).isNull()).count()
        null_percentage = (null_count / record_count * 100) if record_count > 0 else 0
        validation_results['null_counts'][col] = {
            'count': null_count,
            'percentage': null_percentage
        }
        logger.info(f"Column '{col}': {null_count} nulls ({null_percentage:.2f}%)")
    
    # Specific validation based on data type
    if args['data_type'] == 'benefits':
        # Validate benefits data
        required_columns = [
            'application_id', 'applicant_id', 'application_date',
            'state', 'county', 'age', 'family_size', 'annual_income',
            'program', 'eligibility_status'
        ]
        
        missing_columns = [col for col in required_columns if col not in df.columns]
        if missing_columns:
            logger.error(f"Missing required columns: {missing_columns}")
            validation_results['validation_passed'] = False
        
        # Check data quality
        if 'age' in df.columns:
            invalid_age = df.filter((col('age') < 0) | (col('age') > 120)).count()
            if invalid_age > 0:
                logger.warning(f"Found {invalid_age} records with invalid age")
        
        if 'annual_income' in df.columns:
            negative_income = df.filter(col('annual_income') < 0).count()
            if negative_income > 0:
                logger.warning(f"Found {negative_income} records with negative income")
        
        if 'family_size' in df.columns:
            invalid_family = df.filter((col('family_size') < 1) | (col('family_size') > 20)).count()
            if invalid_family > 0:
                logger.warning(f"Found {invalid_family} records with invalid family size")
    
    elif args['data_type'] == 'demographics':
        # Validate demographics data
        required_columns = ['state', 'county', 'population']
        missing_columns = [col for col in required_columns if col not in df.columns]
        if missing_columns:
            logger.error(f"Missing required columns: {missing_columns}")
            validation_results['validation_passed'] = False
    
    # If validation passed, write to raw bucket with timestamp
    if validation_results['validation_passed']:
        from datetime import datetime
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        
        # Determine output path
        file_name = args['source_key'].split('/')[-1].replace('.csv', '')
        output_path = f"s3://{args['raw_bucket']}/validated/{args['data_type']}/{file_name}_{timestamp}"
        
        # Write validated data
        df.coalesce(1).write.mode('overwrite') \
            .option('header', 'true') \
            .csv(output_path)
        
        logger.info(f"Validated data written to: {output_path}")
        
        # Add validation metadata
        metadata_df = spark.createDataFrame([validation_results])
        metadata_path = f"{output_path}_metadata"
        metadata_df.coalesce(1).write.mode('overwrite').json(metadata_path)
        
        logger.info(f"Validation metadata written to: {metadata_path}")
    else:
        raise Exception("Data validation failed")
    
    logger.info("Data validation completed successfully")
    
except Exception as e:
    logger.error(f"Error during data validation: {str(e)}")
    raise e

finally:
    job.commit()