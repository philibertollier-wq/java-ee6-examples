# rest-example ECS Infrastructure - Terraform

This directory contains Terraform configuration files to deploy the rest-example application on AWS ECS with Fargate using a **secure-by-default** architecture.

## Architecture

This Terraform configuration creates a secure ECS deployment with:

- **ECS Cluster** with Container Insights enabled using terraform-aws-modules
- **ECS Service** running on Fargate
- **Security Groups** with least-privilege access (no inbound/outbound by default)
- **CloudWatch Log Group** with KMS encryption
- **VPC Endpoints** for secure AWS service access (ECR, CloudWatch Logs, S3)
- **Optional Public Load Balancer** (only created if explicitly enabled)
- **S3 Bucket** for ALB access logs (only if public access enabled)

## Prerequisites

1. **Terraform** >= 1.0
2. **AWS CLI** configured with appropriate credentials
3. **Existing VPC** with private subnets (and public subnets if enabling public access)
4. **Container image** pushed to ECR

## Usage

### 1. Initialize Terraform

```bash
terraform init
```

### 2. Review and Customize Variables

Create a `terraform.tfvars` file with your configuration:

```bash
# Basic Configuration
app_name = "my-app"
image_uri = "123456789012.dkr.ecr.us-west-2.amazonaws.com/my-app"
image_tag = "latest"
vpc_id = "vpc-12345678"

# Network Configuration
# If Gateway endpoints for Amazon S3 is already setup for this VPC, it will fail to deploy.
private_subnet_ids = ["subnet-12345678", "subnet-87654321"]
public_subnet_ids = ["subnet-public1", "subnet-public2"]

# Load Balancer Configuration
create_alb = true
enable_alb_public_access = false
# (when create_alb=true). For more information, see https://aws.amazon.com/certificate-manager/
ssl_certificate_arn = "arn:aws:acm:Region:123456789012:certificate/certificate_ID"

# Application Configuration
container_port = 3000
desired_count = 1
task_cpu = 256
task_memory = 512
health_check_path = "/"

# Logging Configuration
log_retention_days = 14
```

### 3. Plan the Deployment
```bash
export AWS_REGION="us-west-2"
terraform plan
```

### 4. Apply the Configuration

```bash
terraform apply
```

### 5. Access Your Application

**Private Deployment (default)**: Access via VPC resources or VPN/Direct Connect.

**Public Deployment** (if `create_alb = true`): Access via Load Balancer DNS:

```bash
terraform output load_balancer_dns
```

## Variables

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| app_name | Name of the application | `string` | n/a | yes |
| image_uri | URI of the container image repository | `string` | n/a | yes |
| image_tag | Tag of the container image to deploy | `string` | n/a | yes |
| vpc_id | VPC ID for deployment | `string` | n/a | yes |
| private_subnet_ids | List of private subnet IDs for ECS tasks | `list(string)` | n/a | yes |
| public_subnet_ids | List of public subnet IDs for ALB | `list(string)` | n/a | yes |
| create_alb | Create Application Load Balancer for the service | `bool` | `false` | no |
| enable_alb_public_access | Make the ALB internet-facing (requires create_alb = true) | `bool` | `false` | no |
| container_port | Port the container listens on | `number` | `3000` | no |
| desired_count | Desired number of tasks | `number` | `1` | no |
| task_cpu | CPU units for the task | `number` | `256` | no |
| task_memory | Memory (MB) for the task | `number` | `512` | no |
| health_check_path | Path for ALB health checks | `string` | `"/"` | no |
| log_retention_days | CloudWatch log retention in days | `number` | `14` | no |

## Outputs

| Name | Description |
|------|-------------|
| cluster_name | ECS Cluster Name |
| cluster_arn | ECS Cluster ARN |
| service_name | ECS Service Name |
| service_arn | ECS Service ARN |
| task_definition_arn | ECS Task Definition ARN |
| load_balancer_dns | Load Balancer DNS Name (only available if ALB is created) |
| load_balancer_arn | Load Balancer ARN (only available if ALB is created) |
| load_balancer_type | Load Balancer type (internal or internet-facing) |
| target_group_arn | Target Group ARN (only available if ALB is created) |

## Cleanup

To destroy the infrastructure:

```bash
terraform destroy
```
