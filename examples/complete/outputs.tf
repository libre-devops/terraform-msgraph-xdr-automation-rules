output "automation_rules" {
  description = "Each rule, with its id, name and Graph address, and when it was created and last changed."
  value       = module.xdr_automation_rules.automation_rules
}

output "ids" {
  description = "Map of rule key to its id."
  value       = module.xdr_automation_rules.ids
}
