import json
import boto3
import joblib
import numpy as np
import os
from io import BytesIO
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Initialize S3 client
s3_client = boto3.client('s3')

# Global variables to cache model artifacts
model_artifacts = None

def load_model_artifacts():
    """Load model artifacts from S3"""
    global model_artifacts
    
    if model_artifacts is not None:
        return model_artifacts
    
    try:
        # Get latest model path from environment or use default
        model_bucket = os.environ.get('MODEL_BUCKET', 'odoss-dev-ml-artifacts')
        model_prefix = os.environ.get('MODEL_PREFIX', 'models/eligibility')
        
        # List objects to find latest model
        response = s3_client.list_objects_v2(
            Bucket=model_bucket,
            Prefix=model_prefix,
            Delimiter='/'
        )
        
        # Get latest timestamp folder
        if 'CommonPrefixes' in response:
            timestamps = [p['Prefix'].split('/')[-2] for p in response['CommonPrefixes']]
            latest_timestamp = sorted(timestamps)[-1]
            model_path = f"{model_prefix}/{latest_timestamp}"
        else:
            raise Exception("No model found in S3")
        
        logger.info(f"Loading model from s3://{model_bucket}/{model_path}")
        
        # Load model
        model_obj = s3_client.get_object(Bucket=model_bucket, Key=f"{model_path}/eligibility_model.joblib")
        model = joblib.load(BytesIO(model_obj['Body'].read()))
        
        # Load scaler
        scaler_obj = s3_client.get_object(Bucket=model_bucket, Key=f"{model_path}/scaler.joblib")
        scaler = joblib.load(BytesIO(scaler_obj['Body'].read()))
        
        # Load label encoders
        encoders_obj = s3_client.get_object(Bucket=model_bucket, Key=f"{model_path}/label_encoders.joblib")
        label_encoders = joblib.load(BytesIO(encoders_obj['Body'].read()))
        
        model_artifacts = {
            'model': model,
            'scaler': scaler,
            'label_encoders': label_encoders,
            'model_path': model_path
        }
        
        logger.info("Model artifacts loaded successfully")
        return model_artifacts
        
    except Exception as e:
        logger.error(f"Error loading model artifacts: {str(e)}")
        raise

def predict_eligibility(input_data, artifacts):
    """Make eligibility prediction"""
    model = artifacts['model']
    scaler = artifacts['scaler']
    label_encoders = artifacts['label_encoders']
    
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
        'probability_not_eligible': float(probability[0]),
        'confidence': float(max(probability))
    }

def lambda_handler(event, context):
    """Lambda handler for eligibility predictions"""
    try:
        # Log the incoming event
        logger.info(f"Received event: {json.dumps(event)}")
        
        # Parse request body
        if 'body' in event:
            # API Gateway event
            if isinstance(event['body'], str):
                body = json.loads(event['body'])
            else:
                body = event['body']
        else:
            # Direct invocation
            body = event
        
        # Validate required fields
        required_fields = ['program', 'annual_income', 'family_size']
        for field in required_fields:
            if field not in body:
                return {
                    'statusCode': 400,
                    'headers': {
                        'Content-Type': 'application/json',
                        'Access-Control-Allow-Origin': '*'
                    },
                    'body': json.dumps({
                        'error': f'Missing required field: {field}'
                    })
                }
        
        # Load model artifacts
        artifacts = load_model_artifacts()
        
        # Make prediction
        prediction = predict_eligibility(body, artifacts)
        
        # Add metadata
        response_body = {
            'prediction': prediction,
            'input_data': body,
            'model_version': artifacts['model_path'],
            'timestamp': context.aws_request_id
        }
        
        # Create recommendation based on prediction
        if prediction['eligible']:
            response_body['recommendation'] = f"Based on the provided information, you appear to be eligible for {body['program']}. Please submit a formal application for official determination."
        else:
            response_body['recommendation'] = f"Based on the provided information, you may not be eligible for {body['program']}. Consider exploring other assistance programs or updating your application if circumstances change."
        
        return {
            'statusCode': 200,
            'headers': {
                'Content-Type': 'application/json',
                'Access-Control-Allow-Origin': '*'
            },
            'body': json.dumps(response_body)
        }
        
    except Exception as e:
        logger.error(f"Error processing request: {str(e)}")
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