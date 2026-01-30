# Data sources
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ECS Cluster and Service using terraform-aws-modules
module "ecs" {
  # Version 6.9.0
  source = "git::https://github.com/terraform-aws-modules/terraform-aws-ecs.git?ref=e442fa482ad6ffb3e7998007fb6924bf5199fb27"

  cluster_name = "${var.app_name}-cluster"

  # Cluster configuration
  cluster_configuration = {
    execute_command_configuration = {
      logging = "OVERRIDE"
      log_configuration = {
        cloud_watch_log_group_name = "/ecs/${var.app_name}"
      }
    }
  }

  # Use Fargate capacity provider
  default_capacity_provider_strategy = {
    FARGATE = {
      weight = 100
      base   = 1
    }
  }

  # CloudWatch Log Group configuration
  create_cloudwatch_log_group            = true
  cloudwatch_log_group_retention_in_days = var.log_retention_days
  cloudwatch_log_group_kms_key_id        = aws_kms_key.logs.arn

  # ECS Service configuration
  services = {
    "${var.app_name}-service" = {
      name = "${var.app_name}-service"
      family = "${var.app_name}-task"
      cpu    = var.task_cpu
      memory = var.task_memory

      # Container definition
      container_definitions = {
        "${var.app_name}-container" = {
          cpu       = var.task_cpu
          memory    = var.task_memory
          essential = true
          image     = "${var.image_uri}:${var.image_tag}"
          
          portMappings = [
            {
              name          = "${var.app_name}-port"
              containerPort = var.container_port
              protocol      = "tcp"
            }
          ]

          # CloudWatch logging
          enable_cloudwatch_logging = true
          log_configuration = {
            logDriver = "awslogs"
            options = {
              "awslogs-group"         = "/ecs/${var.app_name}"
              "awslogs-region"        = data.aws_region.current.name
              "awslogs-stream-prefix" = "${var.app_name}-container"
            }
          }
        }
      }

      # Load balancer configuration (only if ALB is created)
      load_balancer = var.create_alb ? {
        service = {
          target_group_arn = aws_lb_target_group.main[0].arn
          container_name   = "${var.app_name}-container"
          container_port   = var.container_port
        }
      } : {}

      # Network configuration 
      subnet_ids = var.private_subnet_ids
      
      # Security group rules - secure by default
      create_security_group = true
      security_group_name = "${var.app_name}-ecs-sg"
      security_group_ingress_rules = var.create_alb ? {
        alb_ingress = {
          description                  = "Allow traffic from ALB to container port"
          from_port                    = var.container_port
          to_port                      = var.container_port
          ip_protocol                  = "tcp"
          referenced_security_group_id = aws_security_group.alb[0].id
        }
      } : {}
      
      security_group_egress_rules = {
        https_egress = {
          description = "Allow HTTPS outbound for ECR image pulls and AWS API calls"
          from_port   = 443
          to_port     = 443
          ip_protocol = "tcp"
          cidr_ipv4   = "0.0.0.0/0"
        }
      }

      task_exec_iam_role_name = "${var.app_name}-task-execution-role"
      tasks_iam_role_name     = "${var.app_name}-task-role"
      
      # Custom IAM policies for task execution role
      task_exec_iam_role_policies = {
        AmazonECSTaskExecutionRolePolicy = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
        KMSAccess = aws_iam_policy.task_execution_kms.arn
      }
      
      # Service configuration
      desired_count = var.desired_count
      
      # Deployment configuration
      deployment_circuit_breaker = {
        enable   = true
        rollback = true
      }
      
      deployment_maximum_percent         = 200
      deployment_minimum_healthy_percent = 100
      
      enable_ecs_managed_tags = true
      enable_execute_command  = false
    }
  }

  tags = {
    Environment = "Production"
    ManagedBy   = "Terraform"
    Project     = var.app_name
  }
}

# KMS Key for CloudWatch Logs
resource "aws_kms_key" "logs" {
  description             = "KMS key for encrypting CloudWatch Logs"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Enable IAM User Permissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "Allow CloudWatch Logs to use the key"
        Effect = "Allow"
        Principal = {
          Service = "logs.amazonaws.com"
        }
        Action = [
          "kms:Encrypt*",
          "kms:Decrypt*",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*"
        ]
        Resource = "*"
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-logs-kms-key"
  }
}

resource "aws_kms_alias" "logs" {
  name          = "alias/${var.app_name}-logs-kms-key"
  target_key_id = aws_kms_key.logs.key_id
}

# IAM Policy for ECS Task Execution Role KMS Access
resource "aws_iam_policy" "task_execution_kms" {
  name        = "${var.app_name}-task-execution-kms-policy"
  description = "KMS permissions for ECS task execution role to access encrypted CloudWatch logs"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "KMSAccess"
        Effect = "Allow"
        Action = [
          "kms:Encrypt",
          "kms:Decrypt",
          "kms:ReEncrypt*",
          "kms:GenerateDataKey*",
          "kms:Describe*"
        ]
        Resource = aws_kms_key.logs.arn
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-task-execution-kms-policy"
  }
}

# Security Group for VPC Endpoints 
resource "aws_security_group" "vpc_endpoints" {
  name_prefix = "${var.app_name}-vpc-endpoints-"
  description = "Security group for ${var.app_name} VPC Endpoints"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow HTTPS traffic from ECS tasks to VPC endpoints"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  tags = {
    Name = "${var.app_name}-vpc-endpoints-sg"
  }
}

# VPC Data source for CIDR block
data "aws_vpc" "selected" {
  id = var.vpc_id
}

# Data source to get route tables associated with the private subnets
data "aws_route_table" "subnet_route_tables" {
  count     = length(var.private_subnet_ids)
  subnet_id = var.private_subnet_ids[count.index]
}

# Local to get unique route table IDs
locals {
  route_table_ids = distinct([for rt in data.aws_route_table.subnet_route_tables : rt.id])
}

# VPC Endpoints for secure AWS service access 
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.app_name}-ecr-api-endpoint"
  }
}

resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.app_name}-ecr-dkr-endpoint"
  }
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${data.aws_region.current.name}.logs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.app_name}-logs-endpoint"
  }
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${data.aws_region.current.name}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = local.route_table_ids

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = "*"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion",
          "s3:ListBucket"
        ]
        Resource = "*"
      }
    ]
  })

  tags = {
    Name = "${var.app_name}-s3-endpoint"
  }
}

# ALB Security Group (only created if ALB is enabled)
resource "aws_security_group" "alb" {
  count = var.create_alb ? 1 : 0
  
  name_prefix = "${var.app_name}-alb-"
  description = "Security group for ${var.app_name} ALB"
  vpc_id      = var.vpc_id

  # Conditional ingress rules based on public/internal ALB
  dynamic "ingress" {
    for_each = var.enable_alb_public_access ? [1] : []
    content {
      description = "Allow HTTPS traffic from the internet"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  dynamic "ingress" {
    for_each = var.enable_alb_public_access ? [] : [1]
    content {
      description = "Allow HTTPS traffic from VPC"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = [data.aws_vpc.selected.cidr_block]
    }
  }

  egress {
    description = "Allow outbound traffic to ECS tasks"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  tags = {
    Name = "${var.app_name}-alb-sg"
  }
}

# S3 Bucket for ALB logs (only for public ALBs)
resource "aws_s3_bucket" "alb_logs" {
  count = var.create_alb && var.enable_alb_public_access ? 1 : 0
  
  bucket = "${var.app_name}-alb-access-logs-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}"

  tags = {
    Name = "${var.app_name}-alb-access-logs"
  }
}

resource "aws_s3_bucket_versioning" "alb_logs" {
  count = var.create_alb && var.enable_alb_public_access ? 1 : 0
  
  bucket = aws_s3_bucket.alb_logs[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "alb_logs" {
  count = var.create_alb && var.enable_alb_public_access ? 1 : 0
  
  bucket = aws_s3_bucket.alb_logs[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "alb_logs" {
  count = var.create_alb && var.enable_alb_public_access ? 1 : 0
  
  bucket = aws_s3_bucket.alb_logs[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "alb_logs" {
  count = var.create_alb && var.enable_alb_public_access ? 1 : 0
  
  bucket = aws_s3_bucket.alb_logs[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "s3:*"
        Resource = [
          "arn:aws:s3:::${var.app_name}-alb-access-logs-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}",
          "arn:aws:s3:::${var.app_name}-alb-access-logs-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}/*"
        ]
      },
      {
        Effect = "Allow"
        Principal = {
          Service = "logdelivery.elasticloadbalancing.amazonaws.com"
        }
        Action = "s3:PutObject"
        Resource = "arn:aws:s3:::${var.app_name}-alb-access-logs-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      }
    ]
  })
}

# Application Load Balancer (conditional: internal or public)
resource "aws_lb" "main" {
  count = var.create_alb ? 1 : 0
  
  name               = "${var.app_name}-alb"
  internal           = !var.enable_alb_public_access
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb[0].id]
  subnets            = var.enable_alb_public_access ? var.public_subnet_ids : var.private_subnet_ids

  enable_deletion_protection = true
  drop_invalid_header_fields = true

  # Access logs only for public ALBs
  dynamic "access_logs" {
    for_each = var.enable_alb_public_access ? [1] : []
    content {
      bucket  = aws_s3_bucket.alb_logs[0].bucket
      prefix  = ""
      enabled = true
    }
  }

  tags = {
    Name = "${var.app_name}-alb"
  }
}

resource "aws_lb_target_group" "main" {
  count = var.create_alb ? 1 : 0
  
  name        = "${var.app_name}-tg"
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200"
    path                = var.health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 5
    unhealthy_threshold = 5
  }

  deregistration_delay = 150

  tags = {
    Name = "${var.app_name}-tg"
  }
}

resource "aws_lb_listener" "main" {
  count = var.create_alb ? 1 : 0
  
  load_balancer_arn = aws_lb.main[0].arn
  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS-1-2-2017-01"
  certificate_arn   = var.ssl_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.main[0].arn
  }

  tags = {
    Name = "${var.app_name}-listener"
  }
}
