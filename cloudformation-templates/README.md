# rest-example ECS Infrastructure - CloudFormation

This directory contains CloudFormation template to deploy the rest-example application on AWS ECS with Fargate using a **secure-by-default** architecture.

## Architecture

This CloudFormation template creates a ECS deployment with:

- **ECS Service** running on Fargate
- **Security Groups** with least-privilege access (no inbound/outbound by default)
- **CloudWatch Log Group** with KMS encryption
- **VPC Endpoints** for secure AWS service access (ECR, CloudWatch Logs, S3)
- **Optional Public Load Balancer** (only created if explicitly enabled)
- **S3 Bucket** for ALB access logs (only if public access enabled)

## Prerequisites

1. **AWS CLI** configured with appropriate credentials
2. **Existing VPC** with private subnets (and public subnets if enabling public access)
3. **Existing certificate from AWS Certificate Manager** when using a load balancer
4. **Container image** pushed to ECR

## Usage

### 1. Review and Customize Parameters

Update `parameters.json` file with your configuration.

### 2. Validate the Template

```bash
aws cloudformation validate-template --template-body file://ecs_infrastructure.json
```

### 3. Deploy the Stack

```bash
aws cloudformation create-stack \
  --stack-name my-app-ecs-infrastructure \
  --template-body file://ecs_infrastructure.json \
  --parameters file://parameters.json \
  --capabilities CAPABILITY_NAMED_IAM
```

### 4. Monitor the Deployment

```bash
aws cloudformation describe-stacks --stack-name my-app-ecs-infrastructure
```

### 5. Access Your Application

**Private Deployment (default)**: Access via VPC resources or VPN/Direct Connect.

**Public Deployment** (if `CreateALB = true`): Access via Load Balancer DNS:

```bash
aws cloudformation describe-stacks \
  --stack-name my-app-ecs-infrastructure \
  --query 'Stacks[0].Outputs[?OutputKey==`LoadBalancerDNS`].OutputValue' \
  --output text
```

## Parameters

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| AppName | Name of the application | `String` | n/a | yes |
| ImageUri | URI of the container image repository | `String` | n/a | yes |
| ImageTag | Tag of the container image to deploy | `String` | n/a | yes |
| VpcId | VPC ID for deployment | `String` | n/a | yes |
| PrivateSubnetIds | List of private subnet IDs for ECS tasks and internal ALB | `CommaDelimitedList` | n/a | yes |
| PublicSubnetIds | List of public subnet IDs for public ALB | `CommaDelimitedList` | `""` | no |
| CreateALB | Create Application Load Balancer for the service | `String` | `false` | no |
| EnableALBPublicAccess | Make the ALB internet-facing (requires CreateALB = true) | `String` | `false` | no |
| ContainerPort | Port the container listens on | `Number` | `3000` | no |
| DesiredCount | Desired number of ECS tasks to run | `Number` | `1` | no |
| TaskCpu | CPU units for the ECS task | `Number` | `256` | no |
| TaskMemory | Memory (MB) for the ECS task | `Number` | `512` | no |
| HealthCheckPath | Path for ALB health checks | `String` | `"/"` | no |
| LogRetentionDays | CloudWatch log retention in days | `Number` | `14` | no |
| VpcCidr | CIDR block of the VPC for VPC endpoint security group access | `String` | `10.0.0.0/16` | no |
| RouteTableIds | List of route table IDs for S3 Gateway endpoint (typically private subnet route tables). Required for ECR image layer downloads. | `CommaDelimitedList` | n/a | yes |
| SSLCertificateArn | ARN of the SSL certificate for HTTPS ALB listener (required if CreateALB = true) | `String` | n/a | no |

## Outputs

| Name | Description |
|------|-------------|
| ClusterName | ECS Cluster Name |
| ClusterArn | ECS Cluster ARN |
| ServiceName | ECS Service Name |
| ServiceArn | ECS Service ARN |
| TaskDefinitionArn | ECS Task Definition ARN |
| LoadBalancerDNS | Load Balancer DNS Name (only available if ALB is created) |
| LoadBalancerArn | Load Balancer ARN (only available if ALB is created) |
| LoadBalancerType | Load Balancer type (internal or internet-facing) |
| TargetGroupArn | Target Group ARN (only available if ALB is created) |

## Cleanup

To destroy the infrastructure:

```bash
aws cloudformation delete-stack --stack-name my-app-ecs-infrastructure
