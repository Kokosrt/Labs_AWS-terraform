provider "aws" {
  region = "eu-north-1"
}

# Динамічний пошук актуального AMI
data "aws_ami" "latest_amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-kernel-6.1-x86_64"]
  }
}

# Task 1 & 2: Оновлені ВМ (змінили тип на t3.small)
resource "aws_instance" "az104_vm1" {
  ami               = data.aws_ami.latest_amazon_linux.id
  instance_type     = "t3.small" # Ось тут ми робимо Resize
  availability_zone = "eu-north-1a"
  tags              = { Name = "az104-vm1" }
}

resource "aws_instance" "az104_vm2" {
  ami               = data.aws_ami.latest_amazon_linux.id
  instance_type     = "t3.small" # І тут робимо Resize
  availability_zone = "eu-north-1b"
  tags              = { Name = "az104-vm2" }
}

# Task 2: Додаємо новий диск на 10 ГБ (Storage Scaling)
resource "aws_ebs_volume" "extra_disk" {
  availability_zone = "eu-north-1a"
  size              = 10
  tags              = { Name = "ExtraDataDisk" }
}

# Підключаємо цей диск до першої машини
resource "aws_volume_attachment" "ebs_att" {
  device_name = "/dev/sdh"
  volume_id   = aws_ebs_volume.extra_disk.id
  instance_id = aws_instance.az104_vm1.id
}
# Task 3: Створення шаблону запуску для Scale Set (Launch Template)
resource "aws_launch_template" "az104_vmss_tpl" {
  name_prefix   = "az104-vmss-tpl-"
  image_id      = data.aws_ami.latest_amazon_linux.id
  instance_type = "t3.micro" # Для Scale Set повернемося до економних мікро-інстансів

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "az104-vmss-instance"
    }
  }
}

# Task 3: Створення самої групи масштабування (Auto Scaling Group)
resource "aws_autoscaling_group" "az104_vmss" {
  name               = "az104-vmss"
  # Вказуємо три зони для максимальної відмовостійкості 
 availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
  desired_capacity   = 4
  max_size           = 5
  min_size           = 1

  launch_template {
    id      = aws_launch_template.az104_vmss_tpl.id
    version = "$Latest"
  }
}