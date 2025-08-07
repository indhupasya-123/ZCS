import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.sql.functions import *
from pyspark.sql.types import *
import logging

# Initialize logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Get job parameters
args = getResolvedOptions(sys.argv, [
    'JOB_NAME',
    'database-name',
    'raw-bucket',
    'silver-bucket',
    'gold-bucket'
])

# Initialize Spark and Glue contexts
sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args['JOB_NAME'], args)

# Configuration
DATABASE_NAME = args['database_name']
RAW_BUCKET = args['raw_bucket']
SILVER_BUCKET = args['silver_bucket']
GOLD_BUCKET = args['gold_bucket']

def process_benefits_data():
    """Main ETL process for benefits data"""
    
    try:
        # Read raw data from S3
        logger.info(f"Reading data from {RAW_BUCKET}")
        
        # Dynamic frame from catalog (assuming crawler has run)
        raw_dynamic_frame = glueContext.create_dynamic_frame.from_catalog(
            database=DATABASE_NAME,
            table_name="raw_benefits_data",
            transformation_ctx="raw_dynamic_frame"
        )
        
        # Convert to Spark DataFrame for easier manipulation
        raw_df = raw_dynamic_frame.toDF()
        
        # Data Quality Checks
        logger.info("Performing data quality checks...")
        initial_count = raw_df.count()
        
        # Remove duplicates
        clean_df = raw_df.dropDuplicates()
        
        # Handle null values in critical fields
        critical_fields = ['recipient_id', 'program_name', 'eligibility_status']
        clean_df = clean_df.dropna(subset=critical_fields)
        
        # Standardize data formats
        clean_df = clean_df.withColumn(
            'eligibility_status',
            upper(col('eligibility_status'))
        )
        
        # Add processing metadata
        clean_df = clean_df.withColumn('processed_timestamp', current_timestamp()) \
                          .withColumn('processing_date', current_date()) \
                          .withColumn('data_quality_score', 
                                     when(col('eligibility_status').isin(['ELIGIBLE', 'NOT_ELIGIBLE']), 1.0)
                                     .otherwise(0.5))
        
        final_count = clean_df.count()
        logger.info(f"Processed {final_count} records from {initial_count} raw records")
        
        # Write to Silver layer (cleaned data)
        silver_path = f"s3://{SILVER_BUCKET}/benefits_data/"
        logger.info(f"Writing cleaned data to {silver_path}")
        
        clean_df.write \
            .mode('overwrite') \
            .partitionBy('processing_date', 'program_name') \
            .parquet(silver_path)
        
        # Create aggregated data for Gold layer
        logger.info("Creating aggregated data for Gold layer...")
        
        # Eligibility summary by program
        program_summary = clean_df.groupBy('program_name', 'eligibility_status') \
            .agg(
                count('*').alias('recipient_count'),
                avg('data_quality_score').alias('avg_quality_score')
            )
        
        # Recipients with multiple benefits
        multi_benefit_recipients = clean_df.filter(col('eligibility_status') == 'ELIGIBLE') \
            .groupBy('recipient_id') \
            .agg(
                count('program_name').alias('benefit_count'),
                collect_list('program_name').alias('benefit_programs')
            ) \
            .filter(col('benefit_count') > 1)
        
        # Write aggregated data to Gold layer
        gold_summary_path = f"s3://{GOLD_BUCKET}/program_summary/"
        program_summary.write \
            .mode('overwrite') \
            .partitionBy('program_name') \
            .parquet(gold_summary_path)
        
        gold_multi_benefit_path = f"s3://{GOLD_BUCKET}/multi_benefit_recipients/"
        multi_benefit_recipients.write \
            .mode('overwrite') \
            .parquet(gold_multi_benefit_path)
        
        logger.info("ETL process completed successfully")
        
        # Update Glue Data Catalog
        update_glue_catalog(clean_df, program_summary, multi_benefit_recipients)
        
    except Exception as e:
        logger.error(f"Error in ETL process: {str(e)}")
        raise e

def update_glue_catalog(silver_df, gold_summary_df, gold_multi_df):
    """Update Glue Data Catalog with processed tables"""
    
    try:
        # Register Silver layer table
        silver_dynamic_frame = DynamicFrame.fromDF(
            silver_df, glueContext, "silver_benefits"
        )
        
        glueContext.write_dynamic_frame.from_catalog(
            frame=silver_dynamic_frame,
            database=DATABASE_NAME,
            table_name="silver_benefits_data",
            transformation_ctx="silver_catalog_update"
        )
        
        # Register Gold layer tables
        gold_summary_dynamic = DynamicFrame.fromDF(
            gold_summary_df, glueContext, "gold_program_summary"
        )
        
        glueContext.write_dynamic_frame.from_catalog(
            frame=gold_summary_dynamic,
            database=DATABASE_NAME,
            table_name="gold_program_summary",
            transformation_ctx="gold_summary_catalog_update"
        )
        
        gold_multi_dynamic = DynamicFrame.fromDF(
            gold_multi_df, glueContext, "gold_multi_benefit"
        )
        
        glueContext.write_dynamic_frame.from_catalog(
            frame=gold_multi_dynamic,
            database=DATABASE_NAME,
            table_name="gold_multi_benefit_recipients",
            transformation_ctx="gold_multi_catalog_update"
        )
        
        logger.info("Glue Data Catalog updated successfully")
        
    except Exception as e:
        logger.error(f"Error updating Glue Catalog: {str(e)}")
        # Don't fail the job if catalog update fails
        pass

# Execute the ETL process
if __name__ == "__main__":
    process_benefits_data()
    job.commit()