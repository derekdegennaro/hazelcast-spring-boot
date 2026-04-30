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

variable "member_desired_count" {
  description = "Number of Hazelcast member ECS task replicas (minimum 2 to form a cluster)"
  type        = number
  default     = 2
}

variable "client_desired_count" {
  description = "Number of Hazelcast client ECS task replicas"
  type        = number
  default     = 2
}

variable "member_service_name" {
  description = "ECS service name for Hazelcast members (used for AWS discovery filtering by clients)"
  type        = string
  default     = "hazelcast-member"
}

variable "client_service_name" {
  description = "ECS service name for Hazelcast clients (ALB-fronted)"
  type        = string
  default     = "hazelcast-client"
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
