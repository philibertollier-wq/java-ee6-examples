variable "app_name" {
  description = "Name of the application"
  type        = string
}

variable "image_tag" {
  description = "Tag of the container image to deploy"
  type        = string
}

variable "image_uri" {
  description = "URI of the container image repository"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for deployment"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for ECS tasks and internal ALB"
  type        = list(string)
}

variable "public_subnet_ids" {
  description = "List of public subnet IDs for public ALB (required if create_alb = true and enable_alb_public_access = true)"
  type        = list(string)
  default     = []
}

variable "create_alb" {
  description = "Create Application Load Balancer for the service"
  type        = bool
  default     = false
}

variable "enable_alb_public_access" {
  description = "Make the ALB internet-facing (requires create_alb = true)"
  type        = bool
  default     = false
  
  validation {
    condition     = var.enable_alb_public_access ? var.create_alb : true
    error_message = "Cannot enable ALB public access without creating ALB first (create_alb = true)."
  }
}

variable "task_cpu" {
  description = "CPU units for the ECS task (256, 512, 1024, 2048, 4096)"
  type        = number
  default     = 256
  
  validation {
    condition     = contains([256, 512, 1024, 2048, 4096], var.task_cpu)
    error_message = "Task CPU must be one of: 256, 512, 1024, 2048, 4096."
  }
}

variable "task_memory" {
  description = "Memory (MB) for the ECS task"
  type        = number
  default     = 512
  
  validation {
    condition = (
      (var.task_cpu == 256 && contains([512, 1024, 2048], var.task_memory)) ||
      (var.task_cpu == 512 && contains([1024, 2048, 3072, 4096], var.task_memory)) ||
      (var.task_cpu == 1024 && contains([2048, 3072, 4096, 5120, 6144, 7168, 8192], var.task_memory)) ||
      (var.task_cpu == 2048 && contains([4096, 5120, 6144, 7168, 8192, 9216, 10240, 11264, 12288, 13312, 14336, 15360, 16384], var.task_memory)) ||
      (var.task_cpu == 4096 && var.task_memory >= 8192 && var.task_memory <= 30720 && var.task_memory % 1024 == 0)
    )
    error_message = "Task memory must be compatible with the selected CPU. See AWS Fargate task size documentation."
  }
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 80
  
  validation {
    condition     = var.container_port > 0 && var.container_port <= 65535
    error_message = "Container port must be between 1 and 65535."
  }
}

variable "desired_count" {
  description = "Desired number of ECS tasks to run"
  type        = number
  default     = 1
  
  validation {
    condition     = var.desired_count >= 0
    error_message = "Desired count must be 0 or greater."
  }
}

variable "health_check_path" {
  description = "Path for ALB health checks"
  type        = string
  default     = "/"
  
  validation {
    condition     = can(regex("^/", var.health_check_path))
    error_message = "Health check path must start with '/'."
  }
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 14
  
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.log_retention_days)
    error_message = "Log retention days must be one of the valid CloudWatch retention periods."
  }
}

variable "ssl_certificate_arn" {
  description = "ARN of the SSL certificate for HTTPS ALB listener (required if create_alb = true)"
  type        = string
  default     = ""
  
  validation {
    condition = var.create_alb ? var.ssl_certificate_arn != "" : true
    error_message = "SSL certificate ARN is required when creating an ALB."
  }
}
