variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "app_name" {
  description = "Application name, used as a prefix for all resources"
  type        = string
  default     = "hazelcast-spring-boot"
}

variable "environment" {
  description = "Deployment environment (e.g. dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "desired_count" {
  description = "Number of ECS task replicas (minimum 2 to test clustering)"
  type        = number
  default     = 2
}

variable "container_cpu" {
  description = "CPU units for the Fargate task (1024 = 1 vCPU)"
  type        = number
  default     = 512
}

variable "container_memory" {
  description = "Memory (MiB) for the Fargate task"
  type        = number
  default     = 1024
}

variable "app_port" {
  description = "HTTP port the Spring Boot application listens on"
  type        = number
  default     = 8080
}

variable "hazelcast_port" {
  description = "Port used for Hazelcast member-to-member communication"
  type        = number
  default     = 5701
}

variable "container_image" {
  description = "Full ECR image URI (e.g. 123456789.dkr.ecr.us-east-1.amazonaws.com/hazelcast-spring-boot:latest). Leave empty to use the ECR repo created by this module."
  type        = string
  default     = ""
}
