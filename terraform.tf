# Terraform Configuration

# This is just our main terraform configuration that connects to AWS and Cloudflare

terraform {
    required_version = ">= 1.5.0"
    required_providers {
        aws = {
            source  = "hashicorp/aws"
            version = "~> 5.0"
        }
        cloudflare = {
            source  = "cloudflare/cloudflare"
            version = "~> 4.0"
        }
        archive = {
            source  = "hashicorp/archive"
            version = "~> 2.4"
        }
    }
}

provider "aws" {
    region = var.aws_region
}

provider "cloudflare" {
    api_token = var.cloudflare_api_token
}