output "cluster_name" {
  description = "ECS Cluster Name"
  value       = module.ecs.cluster_name
}

output "cluster_arn" {
  description = "ECS Cluster ARN"
  value       = module.ecs.cluster_arn
}

output "service_name" {
  description = "ECS Service Name"
  value       = module.ecs.services["${var.app_name}-service"].name
}

output "service_arn" {
  description = "ECS Service ARN"
  value       = module.ecs.services["${var.app_name}-service"].id
}

output "task_definition_arn" {
  description = "ECS Task Definition ARN"
  value       = module.ecs.services["${var.app_name}-service"].task_definition_arn
}

output "load_balancer_dns" {
  description = "Load Balancer DNS Name (only available if ALB is created)"
  value       = var.create_alb ? aws_lb.main[0].dns_name : null
}

output "load_balancer_arn" {
  description = "Load Balancer ARN (only available if ALB is created)"
  value       = var.create_alb ? aws_lb.main[0].arn : null
}

output "load_balancer_type" {
  description = "Load Balancer type (internal or internet-facing)"
  value       = var.create_alb ? (var.enable_alb_public_access ? "internet-facing" : "internal") : null
}

output "target_group_arn" {
  description = "Target Group ARN (only available if ALB is created)"
  value       = var.create_alb ? aws_lb_target_group.main[0].arn : null
}
