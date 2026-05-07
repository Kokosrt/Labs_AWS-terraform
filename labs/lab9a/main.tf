provider "aws" {
  region = "eu-north-1"
}

# 1. ДИНАМІЧНИЙ ПОШУК AMI
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-kernel-6.1-x86_64"]
  }
}

# 2. МЕРЕЖЕВА ІНФРАСТРУКТУРА (VPC, Subnets, IGW)
resource "aws_vpc" "lab9_vpc" {
  cidr_block = "10.90.0.0/16"
  tags = { Name = "lab9-vpc" }
}

resource "aws_subnet" "subnet1" {
  vpc_id            = aws_vpc.lab9_vpc.id
  cidr_block        = "10.90.1.0/24"
  availability_zone = "eu-north-1a"
  map_public_ip_on_launch = true
}

resource "aws_subnet" "subnet2" {
  vpc_id            = aws_vpc.lab9_vpc.id
  cidr_block        = "10.90.2.0/24"
  availability_zone = "eu-north-1b"
  map_public_ip_on_launch = true
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.lab9_vpc.id
}

resource "aws_route_table" "rt" {
  vpc_id = aws_vpc.lab9_vpc.id
}

resource "aws_route" "route" {
  route_table_id         = aws_route_table.rt.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw.id
}

resource "aws_route_table_association" "a1" {
  subnet_id      = aws_subnet.subnet1.id
  route_table_id = aws_route_table.rt.id
}

resource "aws_route_table_association" "a2" {
  subnet_id      = aws_subnet.subnet2.id
  route_table_id = aws_route_table.rt.id
}

# 3. SECURITY GROUP (Доступ по HTTP)
resource "aws_security_group" "sg" {
  name        = "lab9-web-sg"
  vpc_id      = aws_vpc.lab9_vpc.id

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

# 4. LAUNCH TEMPLATES (Код застосунку)
resource "aws_launch_template" "prod" {
  name_prefix   = "lab9-prod-"
  image_id      = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.micro"

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.sg.id]
  }

  user_data = base64encode(<<EOF
#!/bin/bash
yum install -y httpd
echo "<h1>PRODUCTION VERSION</h1>" > /var/www/html/index.html
systemctl start httpd
systemctl enable httpd
EOF
  )
}

resource "aws_launch_template" "staging" {
  name_prefix   = "lab9-staging-"
  image_id      = data.aws_ami.amazon_linux_2023.id
  instance_type = "t3.micro"

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.sg.id]
  }

  user_data = base64encode(<<EOF
#!/bin/bash
yum install -y httpd
echo "<h1>STAGING VERSION (Task 3)</h1>" > /var/www/html/index.html
systemctl start httpd
systemctl enable httpd
EOF
  )
}

# 5. ТАРГЕТ ГРУПИ (Слоти)
resource "aws_lb_target_group" "prod_tg" {
  name     = "prod-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.lab9_vpc.id
}

resource "aws_lb_target_group" "staging_tg" {
  name     = "staging-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.lab9_vpc.id
}

# 6. LOAD BALANCER & LISTENER (Тут робиться Swap)
resource "aws_lb" "alb" {
  name               = "lab9-alb"
  load_balancer_type = "application"
  subnets            = [aws_subnet.subnet1.id, aws_subnet.subnet2.id]
  security_groups    = [aws_security_group.sg.id]
}

resource "aws_lb_listener" "listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    # Для SWAP просто міняй prod_tg на staging_tg тут:
    target_group_arn = aws_lb_target_group.staging_tg.arn 
  }
}

# 7. AUTO SCALING GROUPS (Task 5: Масштабування)
resource "aws_autoscaling_group" "prod_asg" {
  name                = "prod-asg"
  desired_capacity    = 1
  max_size            = 2
  min_size            = 1
  vpc_zone_identifier = [aws_subnet.subnet1.id, aws_subnet.subnet2.id]
  target_group_arns   = [aws_lb_target_group.prod_tg.arn]

  launch_template {
    id      = aws_launch_template.prod.id
    version = "$Latest"
  }
}

resource "aws_autoscaling_group" "staging_asg" {
  name                = "staging-asg"
  desired_capacity    = 1
  max_size            = 2
  min_size            = 1
  vpc_zone_identifier = [aws_subnet.subnet1.id, aws_subnet.subnet2.id]
  target_group_arns   = [aws_lb_target_group.staging_tg.arn]

  launch_template {
    id      = aws_launch_template.staging.id
    version = "$Latest"
  }
}

# ВИВІД ПОСИЛАННЯ
output "alb_url" {
  value = aws_lb.alb.dns_name
}