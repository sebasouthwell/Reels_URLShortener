# Variable Definitions

# AWS region where all resources will be deployed. Must match the region
# where API Gateway and ACM certificate are created (they must be in the same region).

variable "aws_region" {
    description = "The AWS region to deploy the resources"
    type = string
    default = "eu-west-2"
}

# S3 bucket name for storing shortcode JSON files. Each shortcode gets its
# own JSON file (e.g., gh.json, site.json) containing the target URL.

variable "aws_short_url_bucket_name" {
    description = "The name of the S3 bucket to store the short URL Files"
    type = string
    default = "short-url-bucket"
}

# Cloudflare API token with permissions to manage DNS records in the zone.
# This is marked as sensitive to prevent it from appearing in logs or outputs.

variable "cloudflare_api_token" {
    description = "The Cloudflare API token"
    type = string
    sensitive = true
}

# Cloudflare zone ID for the domain where DNS records will be created.
# You can find this in the Cloudflare dashboard under your domain's overview.

variable "cloudflare_zone_id" {
    description = "The Cloudflare zone ID of the domain"
    type = string
    default = "your-zone-id"
}

# The full domain name for the short URL service (e.g., "short.sebasouthwell.co.uk").
# This will be used for the API Gateway custom domain and SSL certificate.

variable "short_domain_name" {
    description = "The short domain name to use for the redirect"
    type = string
    default = "shorts.testdomain.com"
}

# Map of shortcode to target URL mappings. Each key becomes a shortcode that
# redirects to its corresponding value. For example, "gh" -> "https://github.com"
# means visiting short.sebasouthwell.co.uk/gh redirects to GitHub.

variable "short_urls" {
    description = "A map of short URLs to redirect to (key = shortcode, value = target URL)"
    type = map(string)
    default = {
        "gh"   = "https://github.com"
        "site" = "https://example.com"
    }
}
