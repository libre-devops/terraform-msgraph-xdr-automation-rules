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
