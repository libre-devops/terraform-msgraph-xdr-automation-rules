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

One YAML file, [`automation/tasks.yaml`](./automation/tasks.yaml), read with `yamldecode`: a rule that
adds two tasks to each new incident of high severity. It needs no ids. It changes nothing else on an
incident, so it is on from the start.

Runs as a service principal with the Microsoft Graph application permission
`AutomationRules.ReadWrite.All`. Destroying it deletes the rule, not the tasks it has added.

To try it with local state, copy `backend_override.tf.example` to `backend_override.tf`, then run
`terraform init` and `terraform plan`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

`automation/tasks.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  high_severity_incident_tasks:
    display_name: "LDO: first tasks for high-severity incidents"
    triggers_on: case
    case_types: [Incident]
    conditions:
      - property: caseIncidentSeverity
        values: [High]
    action:
      create_case_tasks:
        - display_name: Review related alerts
          description: Look for a user, device or address that the alerts have in common.
          priority: high
        - display_name: Record initial findings
          priority: high
```

`main.tf`

```hcl
# The YAML uses the module's input names, so it passes straight in.
module "xdr_automation_rules" {
  source = "../.."

  automation_rules = yamldecode(file("${path.module}/automation/tasks.yaml")).automation_rules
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
