terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "eu-north-1"
}

resource "aws_s3_bucket" "my_lab_bucket" {
  bucket = "stanislav-lab-bucket-2026" # назва має бути унікальною у всьому світі
}