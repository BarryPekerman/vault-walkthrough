# ANSWER KEY — work through README Step 6.2 manually first.

variable "vault_addr" {
  description = "Address of the Vault server."
  type        = string
  default     = "http://127.0.0.1:8200"
}

variable "vault_token" {
  description = "Vault token used by Terraform to manage resources. Never commit this value — use terraform.tfvars (add to .gitignore)."
  type        = string
  sensitive   = true
}
