#!/usr/bin/env python3
"""
Test the ODOSS API endpoints
"""

import requests
import json
import logging

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# API configuration
API_URL = "https://6g40602g0i.execute-api.us-gov-west-1.amazonaws.com/dev"

def test_ml_prediction():
    """Test ML prediction endpoint"""
    endpoint = f"{API_URL}/predict"
    
    # Test cases
    test_cases = [
        {
            "name": "Low income family with children",
            "data": {
                "program": "SNAP",
                "age": 35,
                "gender": "F",
                "state": "CA",
                "family_size": 4,
                "has_children": True,
                "children_under_5": 2,
                "annual_income": 25000,
                "employment_status": "employed_part_time",
                "has_disability": False,
                "is_veteran": False
            }
        },
        {
            "name": "Disabled veteran",
            "data": {
                "program": "Housing",
                "age": 55,
                "gender": "M",
                "state": "TX",
                "family_size": 2,
                "has_children": False,
                "children_under_5": 0,
                "annual_income": 18000,
                "employment_status": "disabled",
                "has_disability": True,
                "is_veteran": True
            }
        },
        {
            "name": "High income applicant",
            "data": {
                "program": "Medicaid",
                "age": 40,
                "gender": "M",
                "state": "NY",
                "family_size": 3,
                "has_children": True,
                "children_under_5": 1,
                "annual_income": 75000,
                "employment_status": "employed_full_time",
                "has_disability": False,
                "is_veteran": False
            }
        }
    ]
    
    logger.info("Testing ML prediction endpoint...")
    
    for test_case in test_cases:
        logger.info(f"\nTest case: {test_case['name']}")
        
        try:
            response = requests.post(
                endpoint,
                json=test_case['data'],
                headers={'Content-Type': 'application/json'},
                timeout=10
            )
            
            if response.status_code == 200:
                result = response.json()
                prediction = result.get('prediction', {})
                
                logger.info(f"  Program: {test_case['data']['program']}")
                logger.info(f"  Income: ${test_case['data']['annual_income']:,}")
                logger.info(f"  Family size: {test_case['data']['family_size']}")
                logger.info(f"  Prediction: {'ELIGIBLE' if prediction.get('eligible') else 'NOT ELIGIBLE'}")
                logger.info(f"  Confidence: {prediction.get('confidence', 0):.2%}")
                logger.info(f"  Recommendation: {result.get('recommendation', 'N/A')}")
            else:
                logger.error(f"  Error: HTTP {response.status_code}")
                logger.error(f"  Response: {response.text}")
                
        except Exception as e:
            logger.error(f"  Failed to call API: {str(e)}")

def test_analytics_endpoint():
    """Test analytics query endpoint"""
    endpoint = f"{API_URL}/analytics"
    
    logger.info("\nTesting analytics endpoint...")
    
    try:
        # Test summary query
        response = requests.get(
            endpoint,
            params={'limit': 5},
            timeout=10
        )
        
        if response.status_code == 200:
            result = response.json()
            logger.info(f"  Programs analyzed: {result.get('programs_count', 0)}")
            
            summary = result.get('summary', [])
            if summary:
                logger.info("\n  Top programs by recipients:")
                for prog in summary[:3]:
                    logger.info(f"    {prog.get('program_name')}: {prog.get('total_recipients')} recipients")
        else:
            logger.error(f"  Error: HTTP {response.status_code}")
            logger.error(f"  Response: {response.text}")
            
    except Exception as e:
        logger.error(f"  Failed to call API: {str(e)}")

def test_health_endpoint():
    """Test health check endpoint"""
    endpoint = f"{API_URL}/health"
    
    logger.info("\nTesting health endpoint...")
    
    try:
        response = requests.get(endpoint, timeout=5)
        
        if response.status_code == 200:
            result = response.json()
            logger.info(f"  Status: {result.get('status', 'unknown')}")
            logger.info(f"  Timestamp: {result.get('timestamp', 'N/A')}")
        else:
            logger.error(f"  Error: HTTP {response.status_code}")
            
    except Exception as e:
        logger.error(f"  Failed to call API: {str(e)}")

def main():
    """Run all API tests"""
    logger.info("Starting ODOSS API tests")
    logger.info(f"API URL: {API_URL}")
    logger.info("=" * 50)
    
    # Run tests
    test_health_endpoint()
    test_analytics_endpoint()
    test_ml_prediction()
    
    logger.info("\n" + "=" * 50)
    logger.info("API tests completed")

if __name__ == "__main__":
    main()