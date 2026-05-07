provider "aws" {
  region = "eu-north-1"
}

# 1. СЕРЕДОВИЩЕ (Container Apps Environment)
resource "aws_ecs_cluster" "lab9c_env" {
  name = "az104-lab9c-env-v2"
}

# 2. ОБРАЗ ТА КОНФІГУРАЦІЯ (Task Definition)
resource "aws_ecs_task_definition" "app" {
  family                   = "my-app-v2"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = "256"
  memory                   = "512"

  container_definitions = jsonencode([
    {
      name      = "hello-world-app"
      image     = "mcr.microsoft.com/k8se/quickstart:latest"
      essential = true
      portMappings = [
        {
          containerPort = 80
          hostPort      = 80
        }
      ]
    }
  ])
}

# 3. МЕРЕЖА
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# SECURITY GROUP
resource "aws_security_group" "app_sg_v2" {
  name_prefix = "az104-lab09c-sg-"
  vpc_id      = data.aws_vpc.default.id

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

# 4. БАЛАНСУВАЛЬНИК (ALB)
resource "aws_lb" "alb" {
  name               = "az104-app-alb-v2"
  load_balancer_type = "application"
  subnets            = data.aws_subnets.default.ids
  security_groups    = [aws_security_group.app_sg_v2.id]
}

resource "aws_lb_target_group" "tg" {
  name        = "app-tg-v2"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = data.aws_vpc.default.id
  target_type = "ip"
  
  health_check {
    path    = "/"
    matcher = "200"
  }
}

resource "aws_lb_listener" "listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = "80"
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
}

# 5. ЗАПУСК СЕРВІСУ (Container App)
resource "aws_ecs_service" "app_service" {
  name            = "my-app-service-v2"
  cluster         = aws_ecs_cluster.lab9c_env.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  load_balancer {
    target_group_arn = aws_lb_target_group.tg.arn
    container_name   = "hello-world-app"
    container_port   = 80
  }

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.app_sg_v2.id]
    assign_public_ip = true
  }

  depends_on = [aws_lb_listener.listener]
}

# ВИВІД URL
output "application_url" {
  value = "http://${aws_lb.alb.dns_name}"
}