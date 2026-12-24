# Rules that are sensitive as a whole. A sensitive variable makes them so, and not sensitive(), because
# Trivy stops with an error of its own on the value that sensitive() gives.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

variable "automation_rules" {
  description = "One rule."
  type        = any
  sensitive   = true
  default = {
    tasks = {
      triggers_on = "case"
      case_types  = ["Incident"]
      match_all   = true
      action      = { create_case_tasks = [{ display_name = "Look" }] }
    }
  }
}

module "xdr_automation_rules" {
  source = "../.."

  automation_rules = var.automation_rules
}

output "ids" {
  description = "The rules' ids, which the module gives back as sensitive."
  value       = nonsensitive(module.xdr_automation_rules.ids)
}
