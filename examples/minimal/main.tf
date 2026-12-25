# The YAML uses the module's input names, so it passes straight in.
module "xdr_automation_rules" {
  source = "../.."

  automation_rules = yamldecode(file("${path.module}/automation/cases.yaml")).automation_rules
}
