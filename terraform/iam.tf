data "aws_iam_policy_document" "ecs_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# ── Execution Role ────────────────────────────────────────────────────────────
# Used by the ECS agent to pull images from ECR and write logs to CloudWatch.

resource "aws_iam_role" "execution" {
  name               = "${var.app_name}-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy_attachment" "execution_managed" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ── Task Role ─────────────────────────────────────────────────────────────────
# Used by the application itself. Required by the hazelcast-aws discovery
# plugin to call ECS APIs and find other running tasks in the same service.

resource "aws_iam_role" "task" {
  name               = "${var.app_name}-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

data "aws_iam_policy_document" "hazelcast_discovery" {
  # hazelcast-aws ECS discovery: list and describe tasks in this cluster
  statement {
    sid    = "ECSDiscovery"
    effect = "Allow"
    actions = [
      "ecs:ListTasks",
      "ecs:DescribeTasks",
    ]
    resources = ["*"]
  }

  # hazelcast-aws also resolves task private IPs via the EC2 describe API
  statement {
    sid    = "EC2NetworkInterfaceLookup"
    effect = "Allow"
    actions = [
      "ec2:DescribeNetworkInterfaces",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "hazelcast_discovery" {
  name   = "hazelcast-ecs-discovery"
  role   = aws_iam_role.task.id
  policy = data.aws_iam_policy_document.hazelcast_discovery.json
}
