terraform {
  required_version = ">= 1.10"
  required_providers {
    aws        = { source = "hashicorp/aws", version = "~> 6.68" }
    helm       = { source = "hashicorp/helm", version = "~> 3.3" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.3" }
  }
}

provider "aws" {
  region              = var.region
  profile             = var.profile
  allowed_account_ids = var.account_id != null ? [var.account_id] : null
  default_tags {
    tags = { Project = "cld3-dr", ManagedBy = "terraform" }
  }
}

data "aws_eks_cluster" "this" { name = "nube-dr" }

locals {
  k8s_exec_args = concat(["eks", "get-token", "--cluster-name", "nube-dr", "--region", var.region],
  var.profile == null ? [] : ["--profile", var.profile])
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = local.k8s_exec_args
  }
}

provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = local.k8s_exec_args
    }
  }
}
