#!/usr/bin/env python3
"""
Train ML model for benefits eligibility prediction using SageMaker.
"""

import boto3
import pandas as pd
import numpy as np
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import StandardScaler, LabelEncoder
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score, precision_recall_fscore_support, confusion_matrix
import joblib
import json
import os
import logging
from datetime import datetime
import argparse

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

def load_data_from_athena(profile_name='odoss-dev', region='us-gov-west-1'):
    """Load benefits data using Athena query"""
    session = boto3.Session(profile_name=profile_name)
    athena_client = session.client('athena', region_name=region)
    
    query = """
    SELECT 
        application_id,
        state,
        age,
        gender,
        family_size,
        has_children,
        children_under_5,
        annual_income,
        employment_status,
        has_disability,
        is_veteran,
        program,
        eligibility_status,
        processing_days
    FROM "odoss-dev_benefits_catalog".benefits
    """
    
    # Execute query
    response = athena_client.start_query_execution(
        QueryString=query,
        QueryExecutionContext={'Database': 'odoss-dev_benefits_catalog'},
        WorkGroup='odoss-dev-analytics'
    )
    
    query_id = response['QueryExecutionId']
    logger.info(f"Started Athena query: {query_id}")
    
    # Wait for query to complete
    import time
    while True:
        response = athena_client.get_query_execution(QueryExecutionId=query_id)
        status = response['QueryExecution']['Status']['State']
        if status in ['SUCCEEDED', 'FAILED', 'CANCELLED']:
            break
        time.sleep(1)
    
    if status != 'SUCCEEDED':
        raise Exception(f"Query failed with status: {status}")
    
    # Get query results
    result_location = response['QueryExecution']['ResultConfiguration']['OutputLocation']
    
    # Download result file
    s3_client = session.client('s3')
    bucket = result_location.split('/')[2]
    key = '/'.join(result_location.split('/')[3:])
    
    local_file = '/tmp/athena_results.csv'
    s3_client.download_file(bucket, key, local_file)
    
    # Load data
    df = pd.read_csv(local_file)
    logger.info(f"Loaded {len(df)} records from Athena")
    
    return df

def preprocess_data(df):
    """Preprocess data for ML model"""
    logger.info("Preprocessing data...")
    
    # Convert boolean columns
    bool_cols = ['has_children', 'has_disability', 'is_veteran']
    for col in bool_cols:
        df[col] = df[col].map({'true': 1, 'false': 0, True: 1, False: 0}).fillna(0)
    
    # Encode categorical variables
    label_encoders = {}
    categorical_cols = ['state', 'gender', 'employment_status', 'program']
    
    for col in categorical_cols:
        le = LabelEncoder()
        df[col + '_encoded'] = le.fit_transform(df[col].fillna('unknown'))
        label_encoders[col] = le
    
    # Create feature matrix
    feature_cols = [
        'age', 'family_size', 'children_under_5', 'annual_income',
        'has_children', 'has_disability', 'is_veteran',
        'state_encoded', 'gender_encoded', 'employment_status_encoded', 'program_encoded'
    ]
    
    X = df[feature_cols].values
    
    # Create target variable (1 for approved, 0 for denied)
    y = (df['eligibility_status'] == 'approved').astype(int).values
    
    # Scale features
    scaler = StandardScaler()
    X_scaled = scaler.fit_transform(X)
    
    logger.info(f"Preprocessed {X.shape[0]} samples with {X.shape[1]} features")
    
    return X_scaled, y, scaler, label_encoders, feature_cols

def train_model(X, y):
    """Train Random Forest classifier"""
    logger.info("Training Random Forest model...")
    
    # Split data
    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )
    
    # Train model
    model = RandomForestClassifier(
        n_estimators=100,
        max_depth=10,
        min_samples_split=5,
        min_samples_leaf=2,
        random_state=42,
        n_jobs=-1
    )
    
    model.fit(X_train, y_train)
    
    # Evaluate
    y_pred = model.predict(X_test)
    accuracy = accuracy_score(y_test, y_pred)
    precision, recall, f1, _ = precision_recall_fscore_support(y_test, y_pred, average='binary')
    
    logger.info(f"Model performance:")
    logger.info(f"  Accuracy: {accuracy:.3f}")
    logger.info(f"  Precision: {precision:.3f}")
    logger.info(f"  Recall: {recall:.3f}")
    logger.info(f"  F1 Score: {f1:.3f}")
    
    # Feature importance
    feature_importance = pd.DataFrame({
        'feature': ['age', 'family_size', 'children_under_5', 'annual_income',
                   'has_children', 'has_disability', 'is_veteran',
                   'state', 'gender', 'employment_status', 'program'],
        'importance': model.feature_importances_
    }).sort_values('importance', ascending=False)
    
    logger.info("\nTop 5 most important features:")
    for _, row in feature_importance.head().iterrows():
        logger.info(f"  {row['feature']}: {row['importance']:.3f}")
    
    return model, {
        'accuracy': accuracy,
        'precision': precision,
        'recall': recall,
        'f1_score': f1,
        'feature_importance': feature_importance.to_dict('records')
    }

def save_model_artifacts(model, scaler, label_encoders, metrics, output_dir):
    """Save model and associated artifacts"""
    os.makedirs(output_dir, exist_ok=True)
    
    # Save model
    model_path = os.path.join(output_dir, 'eligibility_model.joblib')
    joblib.dump(model, model_path)
    logger.info(f"Saved model to {model_path}")
    
    # Save scaler
    scaler_path = os.path.join(output_dir, 'scaler.joblib')
    joblib.dump(scaler, scaler_path)
    
    # Save label encoders
    encoders_path = os.path.join(output_dir, 'label_encoders.joblib')
    joblib.dump(label_encoders, encoders_path)
    
    # Save metrics
    metrics['training_timestamp'] = datetime.now().isoformat()
    metrics_path = os.path.join(output_dir, 'metrics.json')
    with open(metrics_path, 'w') as f:
        json.dump(metrics, f, indent=2)
    
    logger.info(f"Saved all artifacts to {output_dir}")

def upload_to_s3(local_dir, s3_bucket, s3_prefix, profile_name='odoss-dev', region='us-gov-west-1'):
    """Upload model artifacts to S3"""
    session = boto3.Session(profile_name=profile_name)
    s3_client = session.client('s3', region_name=region)
    
    for root, dirs, files in os.walk(local_dir):
        for file in files:
            local_path = os.path.join(root, file)
            relative_path = os.path.relpath(local_path, local_dir)
            s3_key = os.path.join(s3_prefix, relative_path)
            
            logger.info(f"Uploading {local_path} to s3://{s3_bucket}/{s3_key}")
            s3_client.upload_file(local_path, s3_bucket, s3_key)

def create_inference_script(output_dir):
    """Create inference script for SageMaker deployment"""
    inference_code = '''
import joblib
import json
import numpy as np

def model_fn(model_dir):
    """Load model artifacts"""
    model = joblib.load(f"{model_dir}/eligibility_model.joblib")
    scaler = joblib.load(f"{model_dir}/scaler.joblib")
    label_encoders = joblib.load(f"{model_dir}/label_encoders.joblib")
    
    return {
        'model': model,
        'scaler': scaler,
        'label_encoders': label_encoders
    }

def input_fn(request_body, content_type='application/json'):
    """Parse input data"""
    if content_type == 'application/json':
        input_data = json.loads(request_body)
        return input_data
    else:
        raise ValueError(f"Unsupported content type: {content_type}")

def predict_fn(input_data, model_artifacts):
    """Make predictions"""
    model = model_artifacts['model']
    scaler = model_artifacts['scaler']
    label_encoders = model_artifacts['label_encoders']
    
    # Extract features
    features = []
    features.append(input_data.get('age', 30))
    features.append(input_data.get('family_size', 2))
    features.append(input_data.get('children_under_5', 0))
    features.append(input_data.get('annual_income', 35000))
    features.append(1 if input_data.get('has_children', False) else 0)
    features.append(1 if input_data.get('has_disability', False) else 0)
    features.append(1 if input_data.get('is_veteran', False) else 0)
    
    # Encode categorical features
    state = input_data.get('state', 'CA')
    if state in label_encoders['state'].classes_:
        features.append(label_encoders['state'].transform([state])[0])
    else:
        features.append(0)  # Default encoding
    
    gender = input_data.get('gender', 'M')
    if gender in label_encoders['gender'].classes_:
        features.append(label_encoders['gender'].transform([gender])[0])
    else:
        features.append(0)
    
    employment = input_data.get('employment_status', 'employed_full_time')
    if employment in label_encoders['employment_status'].classes_:
        features.append(label_encoders['employment_status'].transform([employment])[0])
    else:
        features.append(0)
    
    program = input_data.get('program', 'SNAP')
    if program in label_encoders['program'].classes_:
        features.append(label_encoders['program'].transform([program])[0])
    else:
        features.append(0)
    
    # Scale features
    features_array = np.array(features).reshape(1, -1)
    features_scaled = scaler.transform(features_array)
    
    # Make prediction
    prediction = model.predict(features_scaled)[0]
    probability = model.predict_proba(features_scaled)[0]
    
    return {
        'eligible': bool(prediction),
        'probability_eligible': float(probability[1]),
        'probability_not_eligible': float(probability[0])
    }

def output_fn(prediction, content_type='application/json'):
    """Format output"""
    if content_type == 'application/json':
        return json.dumps(prediction)
    else:
        raise ValueError(f"Unsupported content type: {content_type}")
'''
    
    script_path = os.path.join(output_dir, 'inference.py')
    with open(script_path, 'w') as f:
        f.write(inference_code)
    
    logger.info(f"Created inference script at {script_path}")

def main():
    parser = argparse.ArgumentParser(description='Train benefits eligibility model')
    parser.add_argument('--output-dir', default='/tmp/model_artifacts', help='Output directory for model artifacts')
    parser.add_argument('--s3-bucket', default='odoss-dev-ml-artifacts', help='S3 bucket for model storage')
    parser.add_argument('--s3-prefix', default='models/eligibility', help='S3 prefix for model storage')
    parser.add_argument('--profile', default='odoss-dev', help='AWS profile name')
    parser.add_argument('--region', default='us-gov-west-1', help='AWS region')
    
    args = parser.parse_args()
    
    try:
        # Load data
        df = load_data_from_athena(args.profile, args.region)
        
        # Preprocess
        X, y, scaler, label_encoders, feature_cols = preprocess_data(df)
        
        # Train model
        model, metrics = train_model(X, y)
        
        # Save artifacts
        save_model_artifacts(model, scaler, label_encoders, metrics, args.output_dir)
        
        # Create inference script
        create_inference_script(args.output_dir)
        
        # Upload to S3
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        s3_prefix = f"{args.s3_prefix}/{timestamp}"
        upload_to_s3(args.output_dir, args.s3_bucket, s3_prefix, args.profile, args.region)
        
        logger.info(f"\nModel training complete!")
        logger.info(f"Model artifacts uploaded to: s3://{args.s3_bucket}/{s3_prefix}/")
        logger.info(f"Model accuracy: {metrics['accuracy']:.3f}")
        
    except Exception as e:
        logger.error(f"Error during model training: {str(e)}")
        raise

if __name__ == "__main__":
    main()