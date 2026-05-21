terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 4.0"
    }
    # Wir laden den Kubernetes Provider HIER im AWS-Teil
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
  }
}

provider "aws" {
  region     = "us-east-1"
  access_key = var.aws_access_key_id
  secret_key = var.aws_secret_access_key
  token      = var.aws_session_token
}

provider "kubernetes" {
  # Terraform nutzt einfach deine lokale Config, die du vom OpenStack-Teil hast
  config_path = "/home/georg/cloud_services/work/kubeconfig-cloud-services.yaml" 
}

resource "aws_s3_bucket" "velero" {
  bucket        = "velero-backup-cloudserv9-fulda"
  force_destroy = true 

  tags = {
    Name        = "Velero Backup"
    Environment = "Test"
  }
}

resource "aws_s3_bucket_public_access_block" "velero" {
  bucket = aws_s3_bucket.velero.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#resource "kubernetes_namespace" "velero" {
#  metadata {
#    name = "velero"
#  }
#}

resource "kubernetes_secret" "velero_credentials" {
  metadata {
    name      = "cloud-credentials"
    #namespace = kubernetes_namespace.velero.metadata[0].name
    namespace = "velero"
  }

  data = {
    cloud = <<EOT
	[default]
	aws_access_key_id=${var.aws_access_key_id}
	aws_secret_access_key=${var.aws_secret_access_key}
	aws_session_token=${var.aws_session_token}
	EOT
  }
}

output "bucket_name" {
  value = aws_s3_bucket.velero.id
}