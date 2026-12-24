locals {
  files = [for f in fileset("${path.module}/automation", "**/*.{yaml,yml}") : yamldecode(file("${path.module}/automation/${f}"))]

  # Every file's rules in one map. The same key in two files fails the plan, where merge() would
  # quietly keep the last.
  rules = {
    for entry in flatten([
      for f in local.files : [for key, rule in f.automation_rules : { key = key, rule = rule }]
    ]) : entry.key => entry.rule
  }
}

# The YAML uses the module's input names, so it passes straight in. The workspace_ids variable is for
# the rules that say tenant_wide, because the id of a workspace belongs to a tenant and not to a rule.
module "xdr_automation_rules" {
  source = "../.."

  automation_rules = merge(
    local.rules,
    # The workspaces given take the place of tenant_wide. A rule that names its own keeps them.
    {
      for key, rule in local.rules : key => merge(rule, { tenant_wide = false, workspace_ids = var.workspace_ids })
      if length(var.workspace_ids) > 0 && try(rule.tenant_wide, false)
    },
  )
}
