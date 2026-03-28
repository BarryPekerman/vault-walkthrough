# ANSWER KEY — attempt to write this yourself first, then compare.

variable "aws_region" {
  description = "AWS region to deploy all resources into."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Name of the EKS cluster. Used as a prefix for related resources."
  type        = string
  # No default — must be supplied in terraform.tfvars or as a CLI argument.
}

variable "vault_kms_key_alias" {
  description = "KMS key alias for the Vault auto-unseal key. Must start with 'alias/'."
  type        = string
  default     = "alias/vault-unseal"
}

variable "vault_namespace" {
  description = "Kubernetes namespace where Vault will be deployed."
  type        = string
  default     = "vault"
}

variable "eso_namespace" {
  description = "Kubernetes namespace where External Secrets Operator will be deployed."
  type        = string
  default     = "external-secrets"
}

variable "vault_irsa_role_name" {
  description = "Name of the IAM role for the Vault server IRSA binding."
  type        = string
  default     = "vault-irsa"
}

variable "eso_irsa_role_name" {
  description = "Name of the IAM role for the External Secrets Operator IRSA binding."
  type        = string
  default     = "eso-vault-irsa"
}

variable "vault_addr" {
  description = <<-EOT
    Address of the Vault API endpoint, e.g. http://<lb-hostname>:8200.
    Leave empty during the initial apply (eks + kms + irsa steps).
    Populate this after Vault is deployed and initialized, then re-apply
    to configure vault-config.tf resources.
  EOT
  type        = string
  default     = ""
}

variable "vault_token" {
  description = <<-EOT
    Root token for the Vault provider. Obtained from the vault-init step.
    Marked sensitive so it is redacted from Terraform output.
    Prefer setting this via the TF_VAR_vault_token environment variable
    rather than writing it to terraform.tfvars.
  EOT
  type      = string
  sensitive = true
  default   = null
}
