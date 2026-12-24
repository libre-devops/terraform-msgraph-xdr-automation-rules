# The YAML uses the module's input names, so it passes straight in.
module "xdr_automation_rules" {
  source = "../.."

  automation_rules = yamldecode(file("${path.module}/automation/tasks.yaml")).automation_rules
}
