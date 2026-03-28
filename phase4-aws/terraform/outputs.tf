# ANSWER KEY — attempt to write this yourself first, then compare.

output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "API server endpoint of the EKS cluster."
  value       = module.eks.cluster_endpoint
}

output "vault_namespace" {
  description = "Kubernetes namespace where Vault is deployed."
  value       = var.vault_namespace
}

output "eso_namespace" {
  description = "Kubernetes namespace where External Secrets Operator is deployed."
  value       = var.eso_namespace
}

output "vault_irsa_role_arn" {
  description = "ARN of the IAM role assigned to the Vault server service account via IRSA."
  value       = aws_iam_role.vault_irsa.arn
}

output "eso_irsa_role_arn" {
  description = "ARN of the IAM role assigned to the External Secrets Operator service account via IRSA."
  value       = aws_iam_role.eso_irsa.arn
}
