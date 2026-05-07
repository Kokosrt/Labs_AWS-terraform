provider "aws" {
  region = "eu-north-1"
}

# 1. КЛАСТЕР (Task 1)
resource "aws_ecs_cluster" "lab9b_cluster" {
  name = "az104-lab9b-cluster"
}

# 2. ГРУПА ЛОГІВ (Task 2 - Verify Logs)
resource "aws_cloudwatch_log_group" "ecs_log_group" {
  name              = "/ecs/az104-lab9b"
  retention_in_days = 1
}

# 3. IAM РОЛЬ (Потрібна для логів)
resource "aws_iam_role" "ecs_task_execution_role" {
  name = "az104-lab9b-task-exec-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_role_policy" {
  role       = aws_iam_role.ecs_task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# 4. TASK DEFINITION (Опис контейнера) [cite: 25, 27]
resource "aws_ecs_task_definition" "app" {
  family                   = "az104-c1"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_task_execution_role.arn

  container_definitions = jsonencode([
    {
      name      = "hello-world"
      image     = "mcr.microsoft.com/azuredocs/aci-helloworld" # Образ з лаби [cite: 41]
      essential = true
      portMappings = [
        {
          containerPort = 80
          hostPort      = 80
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = "/ecs/az104-lab9b"
          "awslogs-region"        = "eu-north-1"
          "awslogs-stream-prefix" = "ecs"
        }
      }
    }
  ])
}

# 5. МЕРЕЖА
data "aws_vpc" "default" { default = true }
data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# 6. SECURITY GROUP [cite: 52]
resource "aws_security_group" "aci_sg" {
  name   = "az104-lab09b-sg"
  vpc_id = data.aws_vpc.default.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 7. СЕРВІС (Запуск контейнера) [cite: 82, 83]
resource "aws_ecs_service" "main" {
  name            = "az104-c1-service"
  cluster         = aws_ecs_cluster.lab9b_cluster.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.aci_sg.id]
    assign_public_ip = true
  }
}