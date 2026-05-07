provider "aws" {
  region = "eu-north-1"
}

# 1. Створюємо мережу (аналог 10.60.0.0 з методички)
resource "aws_vpc" "vpc_lab6" {
  cidr_block           = "10.60.0.0/16"
  enable_dns_hostnames = true
  tags = { Name = "AZ104-Lab06-VPC" }
}

# 2. Створюємо дві підмережі в РІЗНИХ зонах (Availability Zones)
resource "aws_subnet" "subnet_0" {
  vpc_id            = aws_vpc.vpc_lab6.id
  cidr_block        = "10.60.0.0/24"
  availability_zone = "eu-north-1a"
  map_public_ip_on_launch = true
  tags = { Name = "Subnet0-10.60.0.0" }
}

resource "aws_subnet" "subnet_1" {
  vpc_id            = aws_vpc.vpc_lab6.id
  cidr_block        = "10.60.1.0/24"
  availability_zone = "eu-north-1b"
  map_public_ip_on_launch = true
  tags = { Name = "Subnet1-10.60.1.0" }
}

# 3. Вихід в інтернет
resource "aws_internet_gateway" "igw_lab6" {
  vpc_id = aws_vpc.vpc_lab6.id
  tags = { Name = "IGW-Lab06" }
}

resource "aws_route_table" "rt_lab6" {
  vpc_id = aws_vpc.vpc_lab6.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw_lab6.id
  }
}

resource "aws_route_table_association" "a0" {
  subnet_id      = aws_subnet.subnet_0.id
  route_table_id = aws_route_table.rt_lab6.id
}

resource "aws_route_table_association" "a1" {
  subnet_id      = aws_subnet.subnet_1.id
  route_table_id = aws_route_table.rt_lab6.id
}
resource "aws_security_group" "alb_sg" {
  name   = "alb-sg"
  vpc_id = aws_vpc.vpc_lab6.id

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

resource "aws_security_group" "web_sg" {
  name   = "web-server-sg"
  vpc_id = aws_vpc.vpc_lab6.id

  ingress {
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

data "aws_ami" "latest_linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_instance" "web_1" {
  ami                    = data.aws_ami.latest_linux.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.subnet_0.id
  vpc_security_group_ids = [aws_security_group.web_sg.id]
  user_data              = <<-EOF
              #!/bin/bash
              yum update -y
              yum install -y httpd
              systemctl start httpd
              systemctl enable httpd
              echo "<h1>Привіт! Я Server 1</h1>" > /var/www/html/index.html
              EOF
  tags = { Name = "Web-Server-1" }
}

resource "aws_instance" "web_2" {
  ami                    = data.aws_ami.latest_linux.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.subnet_1.id
  vpc_security_group_ids = [aws_security_group.web_sg.id]
  user_data              = <<-EOF
              #!/bin/bash
              yum update -y
              yum install -y httpd
              systemctl start httpd
              systemctl enable httpd
              echo "<h1>Привіт! Я Server 2</h1>" > /var/www/html/index.html
              EOF
  tags = { Name = "Web-Server-2" }
}

resource "aws_lb" "lab6_alb" {
  name               = "lab6-load-balancer"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [aws_subnet.subnet_0.id, aws_subnet.subnet_1.id]
}

resource "aws_lb_target_group" "tg" {
  name     = "lab6-target-group"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.vpc_lab6.id
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.lab6_alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
}

resource "aws_lb_target_group_attachment" "att_1" {
  target_group_arn = aws_lb_target_group.tg.arn
  target_id        = aws_instance.web_1.id
  port             = 80
}

resource "aws_lb_target_group_attachment" "att_2" {
  target_group_arn = aws_lb_target_group.tg.arn
  target_id        = aws_instance.web_2.id
  port             = 80
}

output "lb_dns_name" {
  value = aws_lb.lab6_alb.dns_name
}
# Оновлюємо Target Group, щоб додати функцію Application Gateway (Sticky Sessions)
resource "aws_lb_target_group" "tg_app_gw" {
  name     = "lab6-app-gateway-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.vpc_lab6.id

  stickiness {
    type            = "lb_cookie"
    cookie_duration = 86400 # Сесія триватиме 1 день
    enabled         = true
  }
}

# Оновлюємо Listener, щоб він використовував нову групу з Sticky Sessions
resource "aws_lb_listener_rule" "app_gw_rule" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg_app_gw.arn
  }

  condition {
    path_pattern {
      values = ["/"]
    }
  }
}

# Прив'язуємо сервери до нової "Application Gateway" групи
resource "aws_lb_target_group_attachment" "gw_att_1" {
  target_group_arn = aws_lb_target_group.tg_app_gw.arn
  target_id        = aws_instance.web_1.id
  port             = 80
}

resource "aws_lb_target_group_attachment" "gw_att_2" {
  target_group_arn = aws_lb_target_group.tg_app_gw.arn
  target_id        = aws_instance.web_2.id
  port             = 80
}