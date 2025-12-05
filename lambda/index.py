import json
import os
import time
from datetime import datetime, timedelta
import boto3
from botocore.exceptions import ClientError

# Initialize S3 client
s3 = boto3.client('s3')

# This is just a basic in-memory cache, 
url_cache = {}
CACHE_TTL_SECONDS = 30  # 30 second cache, the box will stay active for this amount of time before going cold (this can't be too long as Lambda charges by execution time)

BUCKET_NAME = os.environ.get('BUCKET_NAME')


def get_url(shortcode):
    """
    Returns the target URL for a given shortcode from S3,
    and returns it from Cache if available
    """
    now = time.time()
    
    # Check cache first
    if shortcode in url_cache:
        cached = url_cache[shortcode]
        if now - cached['timestamp'] < CACHE_TTL_SECONDS:
            return cached['url']
    
    # Fetch from S3
    key = f"{shortcode}.json"
    
    try:
        response = s3.get_object(Bucket=BUCKET_NAME, Key=key)
        body = response['Body'].read().decode('utf-8')
        result = json.loads(body)
        target_url = result.get('url')
        
        # Update cache
        url_cache[shortcode] = {
            'url': target_url,
            'timestamp': now
        }
        
        return target_url
    except ClientError as e:
        error_code = e.response.get('Error', {}).get('Code', '')
        if error_code == 'NoSuchKey':
            return None  # Shortcode not found
        print(f'Error fetching {key} from S3: {e}')
        raise
    except Exception as e:
        print(f'Unexpected error fetching {key} from S3: {e}')
        raise


def handler(event, context):
    """
    This is the main Lambda handler function.
    It just processes the incoming request, fetches the target URL from the s3 bucket.
    """
    try:
        # We get the shortcode from the path parameter
        shortcode = event.get('pathParameters', {}).get('code') if event.get('pathParameters') else None
        
        if not shortcode:
            return {
                'statusCode': 400,
                'headers': {
                    'Content-Type': 'text/plain'
                },
                'body': 'Missing shortcode'
            }
        
        # Get target URL from S3 (fetches only the specific shortcode file)
        target_url = get_url(shortcode)
        
        if not target_url:
            return {
                'statusCode': 404,
                'headers': {
                    'Content-Type': 'text/plain'
                },
                'body': f'Shortcode "{shortcode}" not found'
            }
        
        # Return 301 redirect
        return {
            'statusCode': 301,
            'headers': {
                'Location': target_url
            },
            'body': ''
        }
        
    except Exception as e:
        print(f'Error processing request: {e}')
        return {
            'statusCode': 500,
            'headers': {
                'Content-Type': 'text/plain'
            },
            'body': 'Internal server error'
        }

