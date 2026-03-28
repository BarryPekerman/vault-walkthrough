# ANSWER KEY — work through README Step 6 manually first.
# Terraform configuration for the Vault provider.
# No backend block — state is stored locally (terraform.tfstate).

terraform {
  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 4.0"
    }
  }
}

provider "vault" {
  address = var.vault_addr
  token   = var.vault_token
}
