provider "aws" {
  region = "eu-north-1"
}

resource "aws_vpc" "lab_vpc" {
  cidr_block           = "10.200.0.0/16"
  enable_dns_hostnames = true

  tags = {
    Name = "AZ104-Lab04-VPC"
  }
}

resource "aws_subnet" "public_subnet" {
  vpc_id     = aws_vpc.lab_vpc.id
  cidr_block = "10.200.1.0/24"
  map_public_ip_on_launch = true 

  tags = {
    Name = "Public-Subnet"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.lab_vpc.id

  tags = {
    Name = "Main-IGW"
  }
}
# Створення групи безпеки (аналог NSG)
resource "aws_security_group" "lab_sg" {
  name        = "allow_web_traffic"
  description = "Allow SSH and HTTP inbound traffic"
  vpc_id      = aws_vpc.lab_vpc.id

  # Дозволяємо SSH (порт 22)
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"] # В ідеалі тут має бути тільки твій IP
  }

  # Дозволяємо HTTP (порт 80)
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Дозволяємо весь вихідний трафік
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "AZ104-Lab04-SG"
  }
}
# Таблиця маршрутів
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.lab_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "Public-Route-Table"
  }
}

# Прив'язка таблиці до підмережі
resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public_subnet.id
  route_table_id = aws_route_table.public_rt.id
}

# ==========================================
# ПРОДОВЖЕННЯ ЗАВДАННЯ 1: ДРУГА МЕРЕЖА
# ==========================================
resource "aws_vpc" "lab_vpc_2" {
  cidr_block           = "10.201.0.0/16"
  enable_dns_hostnames = true
  
  tags = {
    Name = "AZ104-Lab04-VPC2"
  }
}

resource "aws_subnet" "subnet_vpc2" {
  vpc_id     = aws_vpc.lab_vpc_2.id
  cidr_block = "10.201.1.0/24"
  
  tags = {
    Name = "VPC2-Subnet"
  }
}

# ==========================================
# ЗАВДАННЯ 2: ВІРТУАЛЬНІ МАШИНИ (EC2)
# ==========================================
# 1. Автоматично шукаємо найсвіжіший безкоштовний образ Amazon Linux
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# 2. Створюємо першу віртуальну машину (vm0) у першій мережі (Public Subnet)
resource "aws_instance" "vm0" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro" # Безкоштовний тип інстансу (підходить для Стокгольма)
  subnet_id     = aws_subnet.public_subnet.id
  vpc_security_group_ids = [aws_security_group.lab_sg.id]

  tags = {
    Name = "az104-04-vm0"
  }
}

# ==========================================
# ЗАВДАННЯ 4: З'ЄДНАННЯ МЕРЕЖ (VPC PEERING)
# ==========================================
# 1. Створюємо з'єднання між двома мережами
resource "aws_vpc_peering_connection" "lab_peering" {
  vpc_id        = aws_vpc.lab_vpc.id      # Хто ініціює (VPC 1)
  peer_vpc_id   = aws_vpc.lab_vpc_2.id    # До кого підключаємось (VPC 2)
  auto_accept   = true                    # Автоматично приймаємо запит

  tags = {
    Name = "AZ104-Lab04-Peering"
  }
}

# 2. Вчимо першу мережу (VPC 1) ходити в другу мережу
resource "aws_route" "route_to_vpc2" {
  route_table_id            = aws_route_table.public_rt.id
  destination_cidr_block    = aws_vpc.lab_vpc_2.cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.lab_peering.id
}

# 3. Створюємо таблицю маршрутів для другої мережі (VPC 2)
resource "aws_route_table" "rt_vpc2" {
  vpc_id = aws_vpc.lab_vpc_2.id

  # Вчимо другу мережу ходити назад у першу
  route {
    cidr_block                = aws_vpc.lab_vpc.cidr_block
    vpc_peering_connection_id = aws_vpc_peering_connection.lab_peering.id
  }

  tags = {
    Name = "VPC2-Route-Table"
  }
}

# 4. Прив'язуємо таблицю до підмережі у VPC 2
resource "aws_route_table_association" "vpc2_assoc" {
  subnet_id      = aws_subnet.subnet_vpc2.id
  route_table_id = aws_route_table.rt_vpc2.id
}

# ==========================================
# ФІНАЛ: ДРУГА МАШИНА ДЛЯ ПЕРЕВІРКИ ЗВ'ЯЗКУ
# ==========================================

# 1. Створюємо групу безпеки для другої мережі (дозволяємо Ping)
resource "aws_security_group" "sg_vpc2" {
  name        = "allow_ping_vpc2"
  description = "Allow ICMP (Ping) from VPC 1"
  vpc_id      = aws_vpc.lab_vpc_2.id

  ingress {
    from_port   = -1 # Для протоколу ICMP -1 означає всі типи
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [aws_vpc.lab_vpc.cidr_block] # Дозволяємо пінг ТІЛЬКИ з першої мережі (10.200.0.0/16)
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "AZ104-Lab04-SG2" }
}

# 2. Створюємо віртуальну машину (vm1) у другій мережі
resource "aws_instance" "vm1" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t3.micro"
  subnet_id     = aws_subnet.subnet_vpc2.id
  vpc_security_group_ids = [aws_security_group.sg_vpc2.id]

  tags = {
    Name = "az104-04-vm1"
  }
}

# 3. Виводимо IP адресу другої машини в термінал, щоб не шукати її руками
output "vm1_private_ip" {
  value = aws_instance.vm1.private_ip
}