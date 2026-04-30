locals {
  # If no image is provided, construct the ECR URI with a :latest tag.
  # The image must be pushed before the ECS service can start tasks.
  resolved_image = var.container_image != "" ? var.container_image : "${aws_ecr_repository.app.repository_url}:latest"
}

# ── Cluster ───────────────────────────────────────────────────────────────────

resource "aws_ecs_cluster" "main" {
  name = var.app_name

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name       = aws_ecs_cluster.main.name
  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

# ── Logging ───────────────────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.app_name}"
  retention_in_days = 7
}

# ── Member Task Definition ────────────────────────────────────────────────────

resource "aws_ecs_task_definition" "member" {
  family                   = "${var.app_name}-member"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.container_cpu
  memory                   = var.container_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name      = var.member_service_name
      image     = local.resolved_image
      essential = true

      portMappings = [
        {
          name          = "hazelcast"
          containerPort = var.hazelcast_port
          hostPort      = var.hazelcast_port
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "HAZELCAST_MODE",               value = "member"        },
        { name = "HAZELCAST_DISCOVERY_PROVIDER", value = "aws"           },
        { name = "HAZELCAST_AWS_REGION",         value = var.aws_region  }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "ecs-member"
        }
      }

      healthCheck = {
        command     = ["CMD-SHELL", "curl -sf http://localhost:${var.app_port}/api/cluster || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 60
      }
    }
  ])
}

# ── Member Service ────────────────────────────────────────────────────────────

resource "aws_ecs_service" "member" {
  name            = var.member_service_name
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.member.arn
  desired_count   = var.member_desired_count
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 50
  deployment_maximum_percent         = 200

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_members.id]
    assign_public_ip = false
  }

  depends_on = [aws_iam_role_policy_attachment.execution_managed]

  lifecycle {
    ignore_changes = [task_definition]
  }
}

# ── Client Task Definition ────────────────────────────────────────────────────

resource "aws_ecs_task_definition" "client" {
  family                   = "${var.app_name}-client"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.container_cpu
  memory                   = var.container_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name      = var.client_service_name
      image     = local.resolved_image
      essential = true

      portMappings = [
        {
          name          = "http"
          containerPort = var.app_port
          hostPort      = var.app_port
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "HAZELCAST_MODE",                    value = "client"                  },
        { name = "HAZELCAST_DISCOVERY_PROVIDER",      value = "aws"                     },
        { name = "HAZELCAST_AWS_REGION",              value = var.aws_region            },
        { name = "HAZELCAST_AWS_MEMBER_SERVICE_NAME", value = var.member_service_name   }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "ecs-client"
        }
      }

      healthCheck = {
        command     = ["CMD-SHELL", "curl -sf http://localhost:${var.app_port}/api/cluster || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 90
      }
    }
  ])
}

# ── Client Service ────────────────────────────────────────────────────────────

resource "aws_ecs_service" "client" {
  name            = var.client_service_name
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.client.arn
  desired_count   = var.client_desired_count
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 50
  deployment_maximum_percent         = 200

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.ecs_clients.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = var.client_service_name
    container_port   = var.app_port
  }

  depends_on = [
    aws_lb_listener.http,
    aws_iam_role_policy_attachment.execution_managed,
  ]

  lifecycle {
    ignore_changes = [task_definition]
  }
}
