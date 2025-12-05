# Domain Parsing

# We extract the subdomain prefix (e.g., "short" from "short.sebasouthwell.co.uk")
# and the base domain (e.g., "sebasouthwell.co.uk") separately

locals {
    # Extract subdomain prefix (e.g., "url" from "url.sebasouthwell.co.uk")
    domain_prefix = split(".", var.short_domain_name)[0]
    # Extract base domain by taking everything after the first dot
    domain_parts  = split(".", var.short_domain_name)
    base_domain   = join(".", slice(local.domain_parts, 1, length(local.domain_parts)))
}

# S3 Bucket Configuration

# This bucket stores individual JSON files for each shortcode (e.g., gh.json, site.json).
# Each file contains the target URL that the shortcode should redirect to.
# Note: If bucket already exists, you need to import it:
# terraform import aws_s3_bucket.urls_bucket 

resource "aws_s3_bucket" "urls_bucket" {
    bucket = var.aws_short_url_bucket_name
    
    tags = {
        Name = "URL Shortener Data Bucket"
    }
}

# We enable versioning so we can track changes to URLs over time and recover
# from accidental deletions or modifications.

resource "aws_s3_bucket_versioning" "urls_bucket" {
    bucket = aws_s3_bucket.urls_bucket.id

    versioning_configuration {
        status = "Enabled"
    }
}

# We create one S3 object per shortcode, where the key is the shortcode name
# (e.g., "gh.json") and the content is a JSON object with the target URL.
# The etag ensures Terraform detects changes to the URL mappings, if we change it later

resource "aws_s3_object" "url_redirects" {
    for_each = var.short_urls

    bucket  = aws_s3_bucket.urls_bucket.id
    key     = "${each.key}.json"
    content = jsonencode({ url = each.value }) # It just literally stores in a json dict the url with key url
    etag    = md5(jsonencode({ url = each.value }))
}

# IAM Role Configuration

# The Lambda needs an IAM role that allow it to run and access S3 and CloudWatch Logs.

resource "aws_iam_role" "lambda_role" {
    name = "url-shortener-lambda-role"

    assume_role_policy = jsonencode({
        Version = "2012-10-17"
        Statement = [
            {
                Action = "sts:AssumeRole"
                Effect = "Allow"
                Principal = {
                    Service = "lambda.amazonaws.com"
                }
            }
        ]
    })
}

# This just allows the lambda to make logs and to read the S3 bucket.

resource "aws_iam_role_policy" "lambda_s3_policy" {
    name = "lambda-s3-read-policy"
    role = aws_iam_role.lambda_role.id

    policy = jsonencode({
        Version = "2012-10-17"
        Statement = [
            {
                Effect = "Allow"
                Action = [
                    "s3:GetObject"
                ]
                Resource = "${aws_s3_bucket.urls_bucket.arn}/*"
            },
            {
                Effect = "Allow"
                Action = [
                    "logs:CreateLogGroup",
                    "logs:CreateLogStream",
                    "logs:PutLogEvents"
                ]
                Resource = "arn:aws:logs:*:*:*"
            }
        ]
    })
}

# Lambda Function Configuration

# This lambda function is the main event, and it is a python function that does the handling and interacts with the bucket for us.

resource "aws_lambda_function" "url_shortener" {
    filename         = "lambda_function.zip"
    function_name    = "url-shortener"
    role            = aws_iam_role.lambda_role.arn
    handler         = "index.handler"
    source_code_hash = data.archive_file.lambda_zip.output_base64sha256
    runtime         = "python3.12"
    timeout         = 10

    environment {
        variables = {
            BUCKET_NAME = aws_s3_bucket.urls_bucket.id
        }
    }
}

# We package the Lambda function code into a zip file before deployment.
# This data source creates the zip archive from the Python source file.

data "archive_file" "lambda_zip" {
    type        = "zip"
    source_file = "${path.module}/lambda/index.py"
    output_path = "${path.module}/lambda_function.zip"
}

# API Gateway Configuration

# HTTP API Gateway provides the public endpoint that receives requests and
# forwards them to the Lambda function. We use HTTP API (not REST API) as
# it's simpler and more cost-effective for this use case.

resource "aws_apigatewayv2_api" "url_shortener_api" {
    name          = "url-shortener-api"
    protocol_type = "HTTP"
    description   = "URL Shortener API Gateway"
}

# This integration connects the API Gateway to our Lambda function using
# AWS_PROXY integration type, which passes the entire request to Lambda
# and expects a response in API Gateway format.

resource "aws_apigatewayv2_integration" "lambda_integration" {
    api_id           = aws_apigatewayv2_api.url_shortener_api.id
    integration_type = "AWS_PROXY"
    integration_uri  = aws_lambda_function.url_shortener.invoke_arn
}

# We create a catch-all route that matches GET requests with a path parameter
# named "code". This route (GET /{code}) will handle all shortcode requests.

resource "aws_apigatewayv2_route" "redirect_route" {
    api_id    = aws_apigatewayv2_api.url_shortener_api.id
    route_key = "GET /{code}"
    target    = "integrations/${aws_apigatewayv2_integration.lambda_integration.id}"
}

# The stage is the deployment environment for the API. We use "$default" which
# is the default stage for HTTP APIs, and enable auto_deploy so changes are
# automatically deployed without manual stage creation.

resource "aws_apigatewayv2_stage" "default" {
    api_id      = aws_apigatewayv2_api.url_shortener_api.id
    name        = "$default"
    auto_deploy = true
}

# We grant API Gateway permission to invoke the Lambda function. Without this,
# API Gateway would receive a 403 Forbidden error when trying to call Lambda.

resource "aws_lambda_permission" "api_gateway" {
    statement_id  = "AllowExecutionFromAPIGateway"
    action        = "lambda:InvokeFunction"
    function_name = aws_lambda_function.url_shortener.function_name
    principal     = "apigateway.amazonaws.com"
    source_arn    = "${aws_apigatewayv2_api.url_shortener_api.execution_arn}/*/*"
}

# ACM Certificate Configuration
# We use DNS validation, which requires creating DNS records in Cloudflare.
resource "aws_acm_certificate" "api_cert" {
    domain_name       = var.short_domain_name
    validation_method = "DNS"

    lifecycle {
        create_before_destroy = true
    }

    tags = {
        Name = "API Gateway Certificate for ${var.short_domain_name}"
    }
}

# Cloudflare DNS Records for Certificate Validation
# We get a certificate from Cloudflare that we can pass to AWS to validate the domain. So the API Gateway can use it.

resource "cloudflare_record" "cert_validation" {
    for_each = {
        for dvo in aws_acm_certificate.api_cert.domain_validation_options : dvo.domain_name => {
            record_name_raw = dvo.resource_record_name
            name = replace(
                substr(dvo.resource_record_name, length(dvo.resource_record_name) - 1, 1) == "." ? 
                    substr(dvo.resource_record_name, 0, length(dvo.resource_record_name) - 1) : 
                    dvo.resource_record_name,
                ".${local.base_domain}",
                ""
            )
            record = dvo.resource_record_value
            type   = dvo.resource_record_type
        }
    }

    zone_id = var.cloudflare_zone_id
    name    = each.value.name
    content = each.value.record
    type    = each.value.type
    ttl     = 60

    allow_overwrite = true
}

# ACM Certificate Validation
# We validate our external domain as AWS cannot verify it otherwise.

resource "aws_acm_certificate_validation" "api_cert" {
    certificate_arn = aws_acm_certificate.api_cert.arn

    validation_record_fqdns = [
        for dvo in aws_acm_certificate.api_cert.domain_validation_options : dvo.resource_record_name
    ]

    timeouts {
        create = "10m"
    }
}

# API Gateway Custom Domain
# Since our domain was validated we can create an apigateway that links to this domain.
# This just makes an API Gateway Domain Object we can map to a API Gateway later.

resource "aws_apigatewayv2_domain_name" "custom_domain" {
    domain_name = var.short_domain_name

    domain_name_configuration {
        certificate_arn = aws_acm_certificate_validation.api_cert.certificate_arn
        endpoint_type   = "REGIONAL"
        security_policy = "TLS_1_2"
    }

    depends_on = [
        aws_acm_certificate_validation.api_cert,
        cloudflare_record.cert_validation
    ]
}

# API Gateway Domain Mapping
# This is where we connect our API Gateway Domain Object to our API Gateway.

resource "aws_apigatewayv2_api_mapping" "custom_domain" {
    api_id      = aws_apigatewayv2_api.url_shortener_api.id
    domain_name = aws_apigatewayv2_domain_name.custom_domain.id
    stage       = aws_apigatewayv2_stage.default.id

    depends_on = [
        aws_acm_certificate_validation.api_cert,
        aws_apigatewayv2_domain_name.custom_domain
    ]
}

# Cloudflare CNAME Record
# This is just the cloudlfare DNS record that links our API Gateway Domain to our Cloudflare DNS record, so visiting redirects to the gateway.

resource "cloudflare_record" "short_domain" {
    zone_id = var.cloudflare_zone_id
    name    = local.domain_prefix
    type    = "CNAME"
    content = aws_apigatewayv2_domain_name.custom_domain.domain_name_configuration[0].target_domain_name
    proxied = false
    ttl     = 1
}
