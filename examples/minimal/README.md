<!--
  Header for the minimal example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Minimal example

One YAML file, [`automation/cases.yaml`](./automation/cases.yaml), read with `yamldecode`: a rule that
sets the priority of a new generic case to high when its name has `urgent` in it. It needs no ids, and it
is on from the start.

To see it work, make a generic case with that word in its name. Its priority changes within seconds.

Runs as a service principal with the Microsoft Graph application permission
`AutomationRules.ReadWrite.All`. Destroying it deletes the rule, and leaves the priorities it has set.

To try it with local state, copy `backend_override.tf.example` to `backend_override.tf`, then run
`terraform init` and `terraform plan`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

`automation/cases.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  raise_urgent_cases:
    display_name: "LDO: raise the priority of urgent cases"
    triggers_on: case
    # Default is a generic case, the only kind with a priority.
    case_types: [Default]
    conditions:
      - property: caseDisplayName
        operator: contains
        values: [urgent]
    action:
      update_case:
        priority: high
```

`main.tf`

```hcl
# The YAML uses the module's input names, so it passes straight in.
module "xdr_automation_rules" {
  source = "../.."

  automation_rules = yamldecode(file("${path.module}/automation/cases.yaml")).automation_rules
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_xdr_automation_rules"></a> [xdr\_automation\_rules](#module\_xdr\_automation\_rules) | ../.. | n/a |

## Resources

No resources.

## Inputs

No inputs.

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_automation_rules"></a> [automation\_rules](#output\_automation\_rules) | Each rule, with its id, name and Graph address, and when it was created and last changed. |
<!-- END_TF_DOCS -->
