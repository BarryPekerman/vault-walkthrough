# ANSWER KEY — attempt to write this yourself first, then compare.

# ---------------------------------------------------------------------------
# VPC data sources
# ---------------------------------------------------------------------------
# For a learning project we reuse the default VPC and its subnets.
# For production: use a dedicated VPC module (terraform-aws-modules/vpc/aws)
# with private subnets for nodes and public subnets only for load balancers.

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# ---------------------------------------------------------------------------
# EKS cluster
# ---------------------------------------------------------------------------
# Module docs: https://registry.terraform.io/modules/terraform-aws-modules/eks/aws
#
# enable_irsa = true:
#   Creates an aws_iam_openid_connect_provider resource that registers the
#   cluster's OIDC endpoint with AWS IAM. This is the foundation of IRSA —
#   without it, AWS IAM has no way to verify the ServiceAccount JWTs that
#   pods present when calling sts:AssumeRoleWithWebIdentity.
#   The issuer URL is exposed as module.eks.cluster_oidc_issuer_url and used
#   in irsa.tf to build the trust policy condition.

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = "1.31"

  vpc_id     = data.aws_vpc.default.id
  subnet_ids = data.aws_subnets.default.ids

  # Required for IRSA — creates the OIDC identity provider in IAM automatically.
  enable_irsa = true

  # WARNING: Set to false for production. With public access enabled anyone on
  # the internet can reach the Kubernetes API (though they still need valid
  # credentials). In production, restrict to VPN/bastion IPs or disable
  # entirely and access via a private endpoint.
  cluster_endpoint_public_access = true

  eks_managed_node_groups = {
    default = {
      instance_types = ["t3.medium"]

      min_size     = 1
      max_size     = 3
      desired_size = 2

      # t3.medium gives 2 vCPU / 4 GB RAM — enough for Vault (3 pods) + ESO
      # on a learning cluster. Upgrade to m5.large for production Vault HA.
    }
  }

  tags = {
    Project   = "vault-learning"
    ManagedBy = "terraform"
  }
}
