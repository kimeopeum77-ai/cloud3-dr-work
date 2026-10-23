terraform {
  required_version = ">= 1.10"
  required_providers {
    aws     = { source = "hashicorp/aws", version = "~> 6.68" }
    archive = { source = "hashicorp/archive", version = "~> 2.7" } # sunset.tf 의 Lambda 묶음
  }
}

# 리전은 코드에 둔다(각자 기본 리전으로 실행하면 다른 리전에 생긴다). 계정 번호는 코드에 쓰지 않는다(D-3)
provider "aws" {
  region              = var.region
  profile             = var.profile
  allowed_account_ids = var.account_id != null ? [var.account_id] : null
  default_tags {
    tags = { Project = "cld3-dr", ManagedBy = "terraform" }
  }
}
