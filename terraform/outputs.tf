output "ecr_repository_url" {
  description = "ECR repository URL — use this when tagging and pushing your Docker image"
  value       = aws_ecr_repository.app.repository_url
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.main.dns_name
}

output "ecs_cluster_name" {
  description = "Name of the ECS cluster"
  value       = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  description = "Name of the ECS service"
  value       = aws_ecs_service.app.name
}

output "cloudwatch_log_group" {
  description = "CloudWatch log group for container stdout/stderr"
  value       = aws_cloudwatch_log_group.app.name
}

output "push_commands" {
  description = "Commands to build, tag, and push the image to ECR"
  value       = <<-EOT
    aws ecr get-login-password --region ${var.aws_region} \
      | docker login --username AWS --password-stdin ${aws_ecr_repository.app.repository_url}

    docker build -t ${aws_ecr_repository.app.repository_url}:latest .

    docker push ${aws_ecr_repository.app.repository_url}:latest
  EOT
}
