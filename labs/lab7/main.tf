provider "aws" {
  region = "eu-north-1"
}

# Генеруємо рандомний рядок, бо ім'я S3 має бути унікальним у всьому світі
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

# Task 1 & 2: Створення захищеного S3 бакета (аналог Storage Account + Blob Container)
resource "aws_s3_bucket" "lab7_storage" {
  bucket = "az104-lab07-storage-${random_string.suffix.result}"

  tags = {
    Name = "Lab07-Storage"
  }
}

# Блокуємо весь публічний доступ (вимога безпеки з Task 2)
resource "aws_s3_bucket_public_access_block" "block_public" {
  bucket = aws_s3_bucket.lab7_storage.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Вмикаємо версіонування (корисна фішка для безпеки даних)
resource "aws_s3_bucket_versioning" "versioning" {
  bucket = aws_s3_bucket.lab7_storage.id
  versioning_configuration {
    status = "Enabled"
  }
}
# Task 3: Створення структури для файлового сховища (аналог File Share)
resource "aws_s3_object" "file_share_folder" {
  bucket = aws_s3_bucket.lab7_storage.id
  key    = "az104-file-share/" # Слеш у кінці створює імітацію папки
}

# Завантажимо тестовий файл, щоб було що показувати у звіті
resource "aws_s3_object" "test_file" {
  bucket  = aws_s3_bucket.lab7_storage.id
  key     = "az104-file-share/test-report.txt"
  content = "Це тестовий файл для Lab 07 - Manage Storage"
}

# Вивід назви бакета, щоб ти міг легко знайти його в консолі
output "s3_bucket_name" {
  value = aws_s3_bucket.lab7_storage.id
}
# Task 2: Налаштування життєвого циклу (архівування через 30 днів)
resource "aws_s3_bucket_lifecycle_configuration" "bucket-config" {
  bucket = aws_s3_bucket.lab7_storage.id

  rule {
    id     = "archive_old_files"
    status = "Enabled"

    transition {
      days          = 30
      storage_class = "GLACIER"
    }
  }
}

# Task 3: Обмеження доступу за IP (аналог Firewall у Task 1/3)
