# ANSWER KEY — attempt to write this yourself first, then compare.

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 4.0"
    }
  }

  # TODO: Fill in your bucket name, key path, region, and DynamoDB table name.
  # These values cannot be variables — the backend block is evaluated before
  # any Terraform variables are resolved.
  # See ../README.md "Backend Setup" for instructions to create these resources.
  backend "s3" {
    bucket         = "REPLACE-WITH-YOUR-BUCKET-NAME"
    key            = "vault-setup/phase4/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}

# ---------------------------------------------------------------------------
# Providers
# ---------------------------------------------------------------------------

provider "aws" {
  region = var.aws_region
}

# The kubernetes and helm providers are configured using live data from the
# EKS cluster. They depend on module.eks completing first.
#
# aws_eks_cluster_auth returns a short-lived token (15 min) — Terraform
# refreshes it automatically on each plan/apply.

data "aws_eks_cluster" "this" {
  name = module.eks.cluster_name

  depends_on = [module.eks]
}

data "aws_eks_cluster_auth" "this" {
  name = module.eks.cluster_name

  depends_on = [module.eks]
}

provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  token                  = data.aws_eks_cluster_auth.this.token
}

provider "helm" {
  kubernetes {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
    token                  = data.aws_eks_cluster_auth.this.token
  }
}

# The vault provider is configured after the Vault Helm release is deployed
# and initialized. vault_addr and vault_token are set in terraform.tfvars
# (or via TF_VAR_vault_token env var) during the vault-config apply step.
provider "vault" {
  address = var.vault_addr
  token   = var.vault_token
}

# ---------------------------------------------------------------------------
# Shared data sources
# ---------------------------------------------------------------------------

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}
