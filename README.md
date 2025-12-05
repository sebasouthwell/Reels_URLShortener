# REELS_URLShortener
This project is a simple URL shortening service, designed to create a lambda function and API Gateway, (with Cloudflare DNS integration) that shortens URLs for easier sharing and management.
The requirements for this project are as follows:
- AWS CLI installed and configured with appropriate permissions.
- A Cloudflare account with API access (And a domain managed by Cloudflare).

## Modification
To modify the project to suit your needs, follow these steps:
1. Clone the repository to your local machine.
2. Navigate to the project directory.
3. Open the [`test.tfvars`](test.tfvars) file and update the variables as needed:
   - `cloudflare_email`: Your Cloudflare account email.
   - `cloudflare_api_key`: Your Cloudflare API key.
   - `cloudflare_zone_id`: The Zone ID for your domain in Cloudflare.
   - `domain_name`: The domain name you want to use for the URL shortener.
   - `aws_region`: The AWS region where you want to deploy the resources.
   - `short_domain_name`: The subdomain for the shortened URLs like short.sebasouthwell.co.uk
   - `short_urls` : A map of short URL paths to their corresponding long URLs.
4. Save the changes to the `test.tfvars` file.
5. If you're adding extra logic for data collection, then modify the [`lambda_function.py`](lambda_function.py) file accordingly.
6. Save any changes made to the `lambda_function.py` file.

## Deployment
To deploy the URL shortening service, follow these steps:
1. Open a terminal and navigate to the project directory.
2. Initialize the Terraform configuration:
   ```bash
   terraform init
   ```
3. Validate the Terraform configuration:
   ```bash
    terraform validate
    ```
4. Apply the Terraform configuration using the modified `test.tfvars` file:
    ```bash
    terraform apply -var-file="test.tfvars"
    ```
5. Review the plan and confirm the deployment by typing `yes` when prompted.
6. Wait for the deployment to complete. This may take a few minutes. Especially as this current code needs to verify the domain from Cloudflare with AWS which with ACM can take up to 10 minutes usually.

## Usage
Once the deployment is complete, you can start using the URL shortening service.
You should be able to access the shortened URLs using the format:
   ```
   http://<short_domain_name>/<short_path>
   ```
   For example, if you have a short URL path `go` that maps to `https://www.example.com`, you can access it via:
   ```
   http://short.sebasouthwell.co.uk/go
   ```

## Cleanup
To remove the deployed resources and clean up your AWS and Cloudflare configurations, follow these steps:
1. Open a terminal and navigate to the project directory.
2. Run the following command to destroy the resources:
   ```bash
   terraform destroy -var-file="test.tfvars"
   ```
3. Review the plan and confirm the destruction by typing `yes` when prompted.
4. Wait for the destruction process to complete.
