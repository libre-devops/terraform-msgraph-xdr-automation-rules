<!--
  Header for the complete example README. Edit this file, then run `just docs`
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

# Complete example

Four rules in a folder of YAML, [`automation/`](./automation), with a file for each purpose. Terraform
reads the folder with `yamldecode` and passes it to the module, so adding a rule is adding a file. The
same key in two files fails the plan.

| File | What the rule does | What it shows | On |
| ---- | ------------------ | ------------- | -- |
| [`endpoint-incidents.yaml`](./automation/endpoint-incidents.yaml) | Adds tasks to a serious endpoint incident | A check and a group side by side | Yes |
| [`authorised-testing.yaml`](./automation/authorised-testing.yaml) | Resolves the alerts of an authorised security test | An alert rule, a group in a group, and an expiry | No |
| [`escalation.yaml`](./automation/escalation.yaml) | Emails the SOC when an incident becomes high severity | A check of what an update changed | No |
| [`phishing-cases.yaml`](./automation/phishing-cases.yaml) | Raises the priority of generic cases about phishing, and tells the SOC | `update_case` | No |

Three rules are off because they would change or email a real alert or case. To use one, check its
conditions, replace the `example.com` addresses, and set `enabled` to true in its file.

The alert rule covers every workspace in the tenant. To cover only some, give their GUIDs in the
`workspace_ids` variable, or in the rule's file in place of `tenant_wide`.

Runs as a service principal with the Microsoft Graph application permission
`AutomationRules.ReadWrite.All`. Destroying it deletes the rules and does not undo what they have done.

To try it with local state, copy `backend_override.tf.example` to `backend_override.tf`, then run
`terraform init` and `terraform plan`.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

`automation/authorised-testing.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  resolve_authorised_test_alerts:
    display_name: "LDO: resolve alerts from the authorised security test"
    # Off, because it resolves real alerts. Set this to true to use it.
    enabled: false
    # The end of the test, in UTC and in quotes. Graph refuses a time that has passed.
    expiration_date_time: "2035-12-31T23:59:59Z"
    triggers_on: alert
    # Every workspace, unless the workspace_ids variable names some.
    tenant_wide: true
    conditions:
      # One of these is enough. A group can hold a group only where it is an alert rule's one condition.
      - any:
          # A custom detection rule of your own, by its name.
          - property: alertCustomDetectionName
            values: [LDO authorised test beacon]
          - all:
              - property: alertProductName
                values: [Microsoft Defender for Endpoint]
              - property: alertTitle
                operator: contains
                values: [authorised test]
    action:
      update_alert:
        status: resolved
        classification: informationalExpectedActivity
        determination: securityTesting
```

`automation/endpoint-incidents.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  serious_endpoint_incident_tasks:
    display_name: "LDO: first tasks for serious endpoint incidents"
    triggers_on: case
    case_types: [Incident]
    # Both must match: an alert from Defender for Endpoint, and one item of the group.
    conditions:
      - property: caseAlertProductName
        operator: isAnyOf
        values: [Microsoft Defender for Endpoint]
      - any:
          - property: caseIncidentSeverity
            values: [High]
          - property: caseEvidenceDeviceHostName
            operator: isAnyOf
            values: [ldo-dc-01, ldo-dc-02]
    action:
      create_case_tasks:
        - display_name: Confirm the device's owner and purpose
          priority: high
        - display_name: Decide whether to isolate the device
          description: Record the decision and the reason in the incident.
          priority: high
        - display_name: Record initial findings
```

`automation/escalation.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  email_when_severity_becomes_high:
    display_name: "LDO: email the SOC when an incident becomes high severity"
    # Off, because it sends email. Set the recipients, then set this to true to use it.
    enabled: false
    triggers_on: case
    triggers_when: updated
    case_types: [Incident]
    conditions:
      # What the update did, not what the incident holds now.
      - property: caseIncidentSeverity
        change: changedTo
        values: [High]
    action:
      send_case_email:
        recipients: [soc@example.com, soc-lead@example.com]
```

`automation/phishing-cases.yaml`

```yaml
# yaml-language-server: $schema=../../../schema/automation-rules.schema.json
automation_rules:
  prioritise_phishing_cases:
    display_name: "LDO: raise the priority of phishing cases"
    # Off, because it changes real cases. Set this to true to use it.
    enabled: false
    triggers_on: case
    # Default is a generic case, the only kind with a priority.
    case_types: [Default]
    conditions:
      - property: caseDisplayName
        operator: contains
        values: [phishing]
    action:
      update_case:
        priority: high
        email_notification_recipients: [soc@example.com]
```

`main.tf`

```hcl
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

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_workspace_ids"></a> [workspace\_ids](#input\_workspace\_ids) | GUIDs of the Log Analytics workspaces to use in place of tenant\_wide: true. Empty, the default, leaves<br/>every rule as its file has it. | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_automation_rules"></a> [automation\_rules](#output\_automation\_rules) | Each rule, with its id, name and Graph address, and when it was created and last changed. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of rule key to its id. |
<!-- END_TF_DOCS -->
