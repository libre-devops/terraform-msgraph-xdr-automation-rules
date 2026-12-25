<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform MSGraph XDR Automation Rules

Microsoft Defender **automation rules as code**: when an alert is created, or a case is created or
updated, and it matches, do one thing. The rules are written through the Microsoft Graph beta
[`security/automation/rules`](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-rules-overview?view=graph-rest-beta)
API with the [Microsoft/msgraph](https://registry.terraform.io/providers/Microsoft/msgraph/latest)
provider.

[![CI](https://github.com/libre-devops/terraform-msgraph-xdr-automation-rules/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-msgraph-xdr-automation-rules/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-msgraph-xdr-automation-rules?sort=semver&label=release)](https://github.com/libre-devops/terraform-msgraph-xdr-automation-rules/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-msgraph-xdr-automation-rules)](./LICENSE)

---

## Overview

A rule has a trigger, conditions and one action. It can start a playbook, update an alert, email people
about a case, update a case, or [add tasks to it](#actions). A case is an incident (`Incident`) or a
generic case (`Default`). [When a rule acts](#when-a-rule-acts) says what was seen of rules at work.

These are not Microsoft Sentinel automation rules, which are Azure resources beside a Log Analytics
workspace and run Logic Apps. For those, use
[`libre-devops/sentinel-automation-rule/azurerm`](https://registry.terraform.io/modules/libre-devops/sentinel-automation-rule/azurerm/latest).
The `run_playbook` action here starts a playbook generated in Defender, never a Logic App. In the portal
these are most likely the
[enhanced rules](https://learn.microsoft.com/en-us/defender-xdr/siem-defender-create-automation-rules),
and Sentinel's are the standard rules.

- **The key gives the id.** Each rule's id is a GUID worked out from its key, so one key is the same
  rule in every tenant. Applying again after losing the state updates the same rules and adds no
  copies.
- **Every change sends the whole rule.** Graph keeps the stored value of anything a change leaves
  out. The module sends what is not set as an explicit null or an empty list, so a field removed from
  the configuration is removed from the rule.
- **Every plan reads the rule back.** A change made in the portal shows in the plan and the apply puts
  it back, conditions that someone has removed included. A rule deleted in the portal is created again
  under the same id.

## Usage

Keep the rules in YAML and pass them in with `yamldecode`. A schema checks the files in the editor and
in CI, and people who do not know Terraform can change a rule. The YAML uses the module's own input
names, so it goes straight in.

Read [before you use it](#before-you-use-it) before the first apply. The first rule below is on as soon
as it is applied, and changes the priority of real cases. The second is off.

```yaml
# automation/triage.yaml
# yaml-language-server: $schema=https://raw.githubusercontent.com/libre-devops/terraform-msgraph-xdr-automation-rules/main/schema/automation-rules.schema.json
automation_rules:
  raise_ransomware_cases:
    display_name: Raise the priority of ransomware cases
    triggers_on: case
    case_types: [Default] # generic cases, the only ones with a priority
    # Every item must match. A group is one item.
    conditions:
      - property: casePriority
        operator: isNot
        values: [critical]
      - any: # one of these is enough
          - property: caseDisplayName
            operator: contains
            values: [ransomware]
          - property: caseDescription
            operator: contains
            values: [ransomware]
    action:
      update_case:
        priority: high

  resolve_test_alerts:
    enabled: false # until it has been checked in the portal
    triggers_on: alert
    workspace_ids: [11111111-1111-1111-1111-111111111111] # your own: Graph saves a wrong one without an error
    expiration_date_time: "2035-12-31T23:59:59Z"
    conditions:
      - property: alertCustomDetectionName
        values: [Authorised test beacon]
    action:
      update_alert:
        status: resolved
        classification: informationalExpectedActivity
        determination: securityTesting
```

```hcl
terraform {
  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

module "xdr_automation_rules" {
  source  = "libre-devops/xdr-automation-rules/msgraph"
  version = "~> 1.0"

  automation_rules = yamldecode(file("${path.module}/automation/triage.yaml")).automation_rules
}

# Terraform shows an output only when the root module has it. Renaming a key needs the rule's id.
output "ids" {
  value = module.xdr_automation_rules.ids
}
```

[`examples/minimal`](./examples/minimal) reads one file.
[`examples/complete`](./examples/complete) reads a folder with a file for each purpose.

The module and its output in Terraform alone:

```hcl
module "xdr_automation_rules" {
  source  = "libre-devops/xdr-automation-rules/msgraph"
  version = "~> 1.0"

  automation_rules = {
    raise_ransomware_cases = {
      display_name = "Raise the priority of ransomware cases"
      triggers_on  = "case"
      case_types   = ["Default"]
      conditions = [
        { property = "casePriority", operator = "isNot", values = ["critical"] },
        {
          any = [
            { property = "caseDisplayName", operator = "contains", values = ["ransomware"] },
            { property = "caseDescription", operator = "contains", values = ["ransomware"] },
          ]
        },
      ]
      action = { update_case = { priority = "high" } }
    }

    resolve_test_alerts = {
      enabled              = false
      triggers_on          = "alert"
      workspace_ids        = [azurerm_log_analytics_workspace.this.workspace_id] # a workspace of your own
      expiration_date_time = "2035-12-31T23:59:59Z"
      conditions           = [{ property = "alertCustomDetectionName", values = ["Authorised test beacon"] }]
      action = {
        update_alert = {
          status         = "resolved"
          classification = "informationalExpectedActivity"
          determination  = "securityTesting"
        }
      }
    }
  }
}

output "ids" {
  value = module.xdr_automation_rules.ids
}
```

No schema checks rules written this way, and Terraform drops a key it does not know without a word. A
misspelt `conditions` stops the plan, because a rule without conditions needs `match_all = true`. A
misspelt key that may be left out does not stop it, and the rule is made without it. Read the `body` and
the address of each new rule in the plan, for these most of all:

| Slip | The rule that results |
| ---- | --------------------- |
| `enable = false` for `enabled` | is on |
| `op = "isNot"` for `operator` in a check | compares with `is`, the opposite |
| `expiration` for `expiration_date_time` | never expires |
| `changed = "changedTo"` for `change` in a check | compares what the case holds now, so every update of a matching case starts it |
| `trigger_when = "updated"` for `triggers_when` | runs on new cases, not on updates |
| `rule_id` for `id` | is a second rule, beside the one to take over |

What each input becomes in Graph:

| Input | Graph |
| ----- | ----- |
| the map key, or `id` | the id in the rule's address, `security/automation/rules/{id}` |
| `display_name`, or the map key | `displayName` |
| `enabled`, `expiration_date_time`, `triggers_on`, `triggers_when` | `trigger` |
| `workspace_ids` or `tenant_wide` | `scopes`: the GUIDs, or an empty list for the whole tenant |
| `case_types` | a `caseType` condition, the first in the tree |
| `conditions` | `conditions`: a tree in which `any` is an `or` group and `all` is an `and` group |
| `match_all` | nothing. It says that leaving out `conditions` is meant |
| `action` | `action`, with the payload that matches its type |

A plan shows three resources for each rule: `terraform_data.id` holds its id,
`msgraph_update_resource.this` is the rule, and `msgraph_resource_action.delete` is the `DELETE`, which is
sent only when the rule is removed.

What the module sends, and when:

| Change | Call |
| ------ | ---- |
| a rule added or changed, here or in the portal | `PATCH security/automation/rules/{id}` with the whole rule |
| `timeouts`, `retry_error_message_regex`, `ignore_missing_property` or `api_version` changed | the same `PATCH` for every rule. Graph refuses it for a rule whose expiry has passed |
| a rule removed, or the stack destroyed | `DELETE security/automation/rules/{id}` with `If-Match: *` |
| a key or an `id` changed | `DELETE` of the old rule, then `PATCH` of the new one |
| every plan, for each rule already applied | `GET security/automation/rules/{id}` |

## Conditions

Every item in `conditions` must match. An item is one check or one group. A rule with no conditions
acts on every new alert it covers, or on every case of its `case_types`. That has to be asked for with
`match_all: true`.

- A check has a `property`, an `operator` (`is` when not given) and `values`. Several `values` are one
  list: `is`, `contains` and `changedTo` need one of them, `isNot` and `doesNotContain` none of them.
- A check with `change` asks what an update did to the property, not what it holds now. It needs
  `triggers_when: updated`, and takes no `operator`. `changedFrom` and `changedTo` take `values`,
  `changed` and `added` do not.
- A group is `any`, where one of its items is enough, or `all`, where every one must match.
- Graph takes three levels, and the list itself is the first. So a group holds checks, not other
  groups. The exception is an alert rule whose one condition is a group: that group is then the first
  level, and can hold groups.
- Graph takes 50 nodes in a rule: every check, every group, the case type, and the group that the
  module puts around them all.

The tables give what each property is
[documented](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-rule-condition-reference?view=graph-rest-beta)
to take. [When a rule acts](#when-a-rule-acts) says which were tried on a real case.

In `values`, a name from the tables below may be written in any case: the module sends `high` as
`High` where Graph wants that. Every other name, such as `triggers_on` or `classification`, must be
written as shown.

### Alert properties

| Property | Operators | Values |
| -------- | --------- | ------ |
| `alertAnalyticRuleId` | `is`, `isNot` | ids of analytics rules |
| `alertCustomDetectionName` | `is`, `isNot` | names of custom detection rules |
| `alertProductName` | `is`, `isNot` | [product names](#product-names) |
| `alertSeverity` | `is`, `isNot` | `Informational`, `Low`, `Medium`, `High` |
| `alertStatus` | `is`, `isNot` | `New`, `InProgress`, `Resolved`, `Dismissed` |
| `alertTitle` | `contains`, `doesNotContain` | text |

### Case properties

A property for one case type needs `case_types` to name that type alone. "Any" below is `changed`,
`changedFrom` or `changedTo`. `isAnyOf` and `isNoneOf` read a list and ignore case. An empty list matches neither
([propertyArrayCondition](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-propertyarraycondition?view=graph-rest-beta)):
`caseIncidentTags` with `isNoneOf` does not match an incident that has no tags.

| Property | Case types | Operators | `change` | Values |
| -------- | ---------- | --------- | -------- | ------ |
| `caseAssignedTo` | either or both | `is`, `isNot` | any | users |
| `caseDescription`, `caseDisplayName` | either or both | `contains`, `doesNotContain` | any | text |
| `caseDueDate` | either or both | `is`, `isBefore`, `isAfter` | none | one date or time |
| `caseStatus` | either or both | `is`, `isNot` | any | [ids of statuses](#where-the-ids-come-from), not names |
| `caseClosingNotes` | `Default` | `contains`, `doesNotContain` | any | text |
| `casePriority` | `Default` | `is`, `isNot` | any | `veryLow`, `low`, `medium`, `high`, `critical` |
| `caseAlertProductName` | `Incident` | `isAnyOf`, `isNoneOf` | none | [product names](#product-names) |
| `caseAlertTitle` | `Incident` | `isAnyOf`, `isNoneOf` | none | text |
| `caseIncidentCategories` | `Incident` | `isAnyOf`, `isNoneOf` | none | `Reconnaissance`, `ResourceDevelopment`, `InitialAccess`, `Execution`, `Persistence`, `PrivilegeEscalation`, `DefenseEvasion`, `CredentialAccess`, `Discovery`, `LateralMovement`, `Collection`, `CommandAndControl`, `Exfiltration`, `Impact`, `Exploit`, `Evasion`, `ImpairProcessControl`, `InhibitResponseFunction`, `SuspiciousActivity`, `PreAttack` |
| `caseIncidentCustomDetectionRuleIds`, `caseIncidentRelatedAnalyticRuleIds` | `Incident` | `isAnyOf`, `isNoneOf` | none | ids of rules |
| `caseIncidentSeverity` | `Incident` | `is`, `isNot` | any | `Informational`, `Low`, `Medium`, `High` |
| `caseIncidentTags` | `Incident` | `isAnyOf`, `isNoneOf` | `added` | tags that exist in the tenant. `added` matches any new tag |
| `caseCustomField` | `Incident` or `Default` | by the field's type, below | any | values of the field. Needs `field_id` |
| `caseSlaPolicyDictionary` | `Incident` or `Default` | none | `changedFrom`, `changedTo` | `Active`, `AtRisk`, `Breached`, `Paused`, `CompletedMet`, `CompletedBreached`. Needs `sla_policy_id`, once in a rule |

| Type of custom field | Operators |
| -------------------- | --------- |
| Text | `contains`, `doesNotContain` |
| Number | `is`, `isNot` |
| Date and time | `is`, `isBefore`, `isAfter` |
| Options | `is`, `isAnyOf` |

The module cannot see a field's type, so it takes any of these for `caseCustomField`.

### Evidence properties

What an incident's evidence holds, for `Incident` cases only. Each takes `isAnyOf` or `isNoneOf`, and no
`change`. Two checks need not match the same piece of evidence.

| Evidence | Properties |
| -------- | ---------- |
| Analysed message | `caseEvidenceAnalyzedMessageDeliveryAction`, `caseEvidenceAnalyzedMessageDeliveryLocation`, `caseEvidenceAnalyzedMessageP1Sender`, `caseEvidenceAnalyzedMessageP2Sender`, `caseEvidenceAnalyzedMessageRecipientEmailAddress`, `caseEvidenceAnalyzedMessageSenderIp`, `caseEvidenceAnalyzedMessageSubject` |
| Azure resource | `caseEvidenceAzureResourceResourceId`, `caseEvidenceAzureResourceSubscriptionId` |
| Cloud application | `caseEvidenceCloudApplicationAppId`, `caseEvidenceCloudApplicationDisplayName` |
| Device | `caseEvidenceDeviceAzureAdDeviceId`, `caseEvidenceDeviceHostName`, `caseEvidenceDeviceNTDomain`, `caseEvidenceDeviceVersion` |
| DNS | `caseEvidenceDnsDomainName` |
| File | `caseEvidenceFileFileName`, `caseEvidenceFileFilePath`, `caseEvidenceFileHashValue` |
| IoT device | `caseEvidenceIoTDeviceDeviceId`, `caseEvidenceIoTDeviceDeviceName`, `caseEvidenceIoTDeviceDeviceType`, `caseEvidenceIoTDeviceManufacturer`, `caseEvidenceIoTDeviceModel`, `caseEvidenceIoTDeviceOperatingSystem` |
| IP address | `caseEvidenceIpIpAddress` |
| Mailbox | `caseEvidenceMailboxDisplayName`, `caseEvidenceMailboxPrimaryAddress`, `caseEvidenceMailboxUpn` |
| Malware | `caseEvidenceMalwareCategory`, `caseEvidenceMalwareName` |
| Process | `caseEvidenceProcessProcessCommandLine`, `caseEvidenceProcessProcessId` |
| Registry | `caseEvidenceRegistryKeyRegistryKey`, `caseEvidenceRegistryValueRegistryValue` |
| URL | `caseEvidenceUrlUrl` |
| User | `caseEvidenceUserAadTenantId`, `caseEvidenceUserAccountName`, `caseEvidenceUserActiveDirectoryObjectGuid`, `caseEvidenceUserAzureAdUserId`, `caseEvidenceUserDomainName`, `caseEvidenceUserUserPrincipalName`, `caseEvidenceUserUserPuid`, `caseEvidenceUserUserSid` |

### Product names

Graph takes product names only from a list of its own, which it does not publish, and refuses the rule
for any other. These are known to work:

- Microsoft 365 Insider Risk Management
- Microsoft Data Loss Prevention
- Microsoft Defender for Cloud
- Microsoft Defender for Cloud Apps
- Microsoft Defender for Endpoint
- Microsoft Defender for Identity
- Microsoft Defender for IoT
- Microsoft Defender for Office 365
- Microsoft Defender XDR
- Microsoft Entra ID Protection
- Microsoft Sentinel
- Microsoft Threat Intelligence

There may be more, so the module warns about another name and sends it as it is. Names Graph refuses
include `Microsoft 365 Defender`, `Microsoft Entra ID` and `Microsoft Purview Data Loss Prevention`.

## Actions

A rule has exactly one.

| `action` | Rules | Fields |
| -------- | ----- | ------ |
| `run_playbook` | alert rules, and case rules for `[Incident]` | `playbook_id` |
| `update_alert` | alert rules | `status` (`new`, `inProgress`, `resolved`), `classification` and `determination`, all three required, and `assigned_to` |
| `send_case_email` | case rules | `recipients`, 1 to 50 addresses. When an SLA status changes, whoever the case is assigned to [gets the email too](https://learn.microsoft.com/en-us/defender-xdr/case-sla-policies#sla-notifications) |
| `update_case` | case rules | at least one of the fields below |
| `create_case_tasks` | case rules. Defender [was not seen to add a task](#what-the-beta-api-does) | a list of 1 to 10 tasks, each with a `display_name`, and `priority` (`low`, `medium`, `high`; default `medium`), `status` (`new`, `inProgress`, `failed`, `partiallyCompleted`, `skipped`, `completed`; default `new`), `description`, `assigned_to`, `due_date_time` and `closing_notes` |

Which fields `update_case` can set depends on `case_types`:

| `case_types` | Fields |
| ------------ | ------ |
| any | `assigned_to`, `case_status_id`, `description`, `display_name`, `due_date_time` |
| `[Incident]` | `classification`, `determination`, `severity` (`informational`, `low`, `medium`, `high`), `summary`, and `tags`, which are added to the ones the case has, up to 30 in all |
| `[Default]` | `closing_notes`, `priority` (`veryLow`, `low`, `medium`, `high`, `critical`) |
| `[Incident]` or `[Default]` | `custom_fields`, keyed by field id with its hyphens, each with one of `text`, `options`, `number` or `date_time` |

`email_notification_recipients`, up to 30 addresses, goes with any of them but not alone. That `tags` are
added and replace none is
[documented](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-updatecaseactionpayload?view=graph-rest-beta),
and not tested.

Graph takes only these pairs of `classification` and `determination`. `update_case` can set a
classification alone.

| `classification` | `determination` in `update_alert` | Also in `update_case` |
| ---------------- | --------------------------------- | --------------------- |
| `truePositive` | `malware`, `unwantedSoftware`, `multiStagedAttack`, `compromisedAccount`, `phishing`, `maliciousUserActivity`, `other` | `apt`, `securityPersonnel` |
| `falsePositive` | `notMalicious`, `notEnoughDataToValidate`, `other` | |
| `informationalExpectedActivity` | `securityTesting`, `confirmedActivity`, `lineOfBusinessApplication`, `other` | |
| `unknown` | not taken | `unknown` |

### When a rule acts

Seen on one tenant on 25 December 2026, with rules that update a case, on generic cases. Defender acted
within about ten seconds.

| What happens | What the rule does |
| ------------ | ------------------ |
| A case is made, and the rule runs on new cases | It acts if the case matches. Making a case is not an update |
| A case is changed, by a person or by another rule, and the rule runs on updates | It acts if the case matches, whatever was changed. To act on one change only, use a check with `change` |
| A task is added to a case, or deleted | Nothing. That is not an update |
| An SLA policy gives a case another status | A check of `caseSlaPolicyDictionary` with `changedTo` matches each of the six statuses, `Active` for a policy that has just come onto the case too |
| Two rules match at the same moment | Both act. Each is judged on the case as it was then, even if the other has changed it since |
| The rule is new | It counts within a minute of being made |
| The rule is off, has expired or is deleted | Nothing |

- `contains` finds its text anywhere in a name or a description. Capitals do not matter.
- Groups of either kind work, and so do `changed`, `changedFrom` and `changedTo` on a priority or a status, and
  `isBefore` and `isAfter` on a due date. A case without a due date matches neither.
- One action can set several fields at once. The status, name, description, closing notes, due date and
  priority were set together.
- On an incident one rule was tried: it moved the due date about five seconds after a change.

## What the plan refuses

Every problem in every rule is reported in one run, once each rule has the right shape. Terraform stops
first at a rule without `triggers_on` or `action`, or with a value of the wrong type. Each error lists
the problems of one rule, by field:

```text
2 automation rule problem(s):
  - automation_rules["resolve_test_alerts"].conditions[0].operator: must be one of contains, doesNotContain for alertTitle, not is
  - automation_rules["resolve_test_alerts"].action.update_alert.determination: must be one of notMalicious, notEnoughDataToValidate, other with classification falsePositive
```

It refuses:

- a property, operator, change, value, action or field that the tables above do not allow
- an alert rule with neither `workspace_ids` nor `tenant_wide`, or with both. An empty list would
  mean the whole tenant, and that has to be asked for
- a rule with no `conditions`, unless `match_all` is true, and one with both
- an alert rule that runs on an update, or a case rule with a workspace or without `case_types`
- a `caseType` condition. Set `case_types` and the module writes it
- `caseIncidentClassification` and `caseIncidentLastModifiedBy`, which are in Graph's list of
  properties and are refused in every rule
- more than one action, or none
- a time that is not written like `2027-06-30T17:00:00Z`. A `caseDueDate`, `isBefore` or `isAfter`
  check also takes a date alone, or a time with an offset
- an id that is not a GUID, the id of a workspace or of a field in `custom_fields` without its hyphens,
  or two rules with one id
- text longer than Graph takes: 200 characters for a rule's `display_name`, 150 for a case's or a
  task's, 100 for `assigned_to` on an alert and 150 on a case or a task, 50 for a tag, 500 for a
  custom field, and 5,000 for a description, a summary or closing notes. An emoji is one character to the
  plan and two to Graph, so the apply can still refuse a text that is close to its limit

A `retry_error_message_regex` is checked as well. It must not match an answer that worked: not its address,
its status, or the name of a property in it. Nor may it match a 404, which is how Graph says that a rule is
gone. One that matches a name or a text of your own still passes, and repeats the call until its timeout.

A value made in the same run, such as the id of a new workspace, is unknown at plan. The ids, times, text
and values of that rule are then checked at apply, before any rule is added or changed. Its other fields
and all the other rules are still checked at plan. If the apply does find a mistake, a rule that the same
run removes, or gives a new id, may already be deleted. A rule whose `id` is not known at plan is deleted and
made again, even if the id then turns out to be the same.

It warns, without failing, when a rule's expiry has passed, when two rules share a display name, and
when a product name is not one of those known to work.

## Checking the YAML before Terraform

Terraform drops a key it does not know, so a misspelt `expiration_date_time` would go unnoticed.
[`schema/automation-rules.schema.json`](./schema/automation-rules.schema.json) refuses it, along with
nearly everything the plan refuses, in the editor and in CI. `terraform init` puts it in the module's
folder. With [ldo](https://github.com/libre-devops/ldo-cli):

```bash
ldo yaml check automation/ --strict --schema .terraform/modules/xdr_automation_rules/schema/automation-rules.schema.json
```

With [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers):

```powershell
$schema = './.terraform/modules/xdr_automation_rules/schema/automation-rules.schema.json'
if (-not (Test-LdoYaml -Path ./automation -SchemaPath $schema -Strict -Quiet)) { throw 'The YAML does not match the schema.' }
```

`-Quiet` answers true or false. Without it `Test-LdoYaml` lists the problems, and a pipeline step still
passes.

The schema takes a name in Graph's spelling, or with the case of its first letter changed. It leaves
to the plan the count of nodes and SLA policies in a rule, two rules with one id, one workspace or custom
field given in two spellings, and a day that the month does not have. In strict mode both tools also ask
for quotes round a date or a time. They report the same key twice in one file too, where Terraform keeps
the last one without a word.

The schema wants at least one rule in a file. To remove a file's last rule, remove the file, and take
`automation_rules` out of the module block if the block reads that file alone.

In this repository, `just yaml` runs both over the examples, as CI does on Linux and Windows.

## Testing a configuration that uses this module

`terraform test` can plan your configuration without a tenant, and fails on whatever the plan refuses:

```hcl
# tests/rules.tftest.hcl
mock_provider "msgraph" {}

run "plan" {
  command = plan
}
```

- **Name `Microsoft/msgraph` in `required_providers`**, as under [Usage](#usage), and also in any helper
  module that a test runs. Without it the mock does not apply, and the helper module calls Graph with
  your own sign-in.
- **Mock every other provider too**, with `mock_provider "azurerm" {}` when it makes the workspace. One
  that is not mocked signs in.
- **Write `command = plan` in each `run` block.** The default is `apply`.
- **A warning fails a test**, and a test cannot expect one from inside a module. So the configuration must
  have nothing that [the plan warns about](#what-the-plan-refuses).
- **A warning that the plan cannot decide fails it too.** That is so when another resource makes a
  `display_name`, an expiry or a product name in the same run. Give the test that value: an
  `override_resource` block for the other resource, with `override_during = plan`.

## Before you use it

- **Beta.** The API is only in Graph beta, for the
  [global cloud](https://learn.microsoft.com/en-us/graph/api/security-automation-rule-update?view=graph-rest-beta),
  and may change. See [what the beta API does](#what-the-beta-api-does).
- **Licence.** None is named for this API. In the portal such rules need a tenant that can use
  [ISOC](https://learn.microsoft.com/en-us/defender-xdr/isoc-overview), which takes Microsoft Defender
  Suite, Microsoft 365 E5 or Microsoft 365 E7.
- **Run it as a service principal.** It needs the Microsoft Graph application permission
  `AutomationRules.ReadWrite.All`, with admin consent. The provider signs in from the `ARM_*` environment
  variables, or as the service principal that the Azure CLI is signed in as. With this permission it can
  write every rule in the tenant, tenant-wide alert rules included, and so decide what happens to every
  new alert and case. Protect its pipeline to match. To plan,
  [`AutomationRules.Read.All`](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-rules-overview?view=graph-rest-beta#permissions)
  is enough.
- **A plan that works does not show that the identity may write rules.** A plan only reads, and for a new
  rule it calls nothing in Graph.
- **A rule acts by itself.** Create it with `enabled: false` and check it in the Defender portal, under
  **Automation** on the **Automation rules** tab. Then set `enabled` to true here: the next apply undoes a
  change made in the portal.
- **Rules start each other.** A change that a rule makes to a case is an update, and starts the rules on
  updates. Two rules that undo each other's change go on without end. Give a rule on updates a condition
  that no longer matches once it, or another rule, has acted.
- **Whether a rule ran is shown only in Defender.** The API
  [does not show it](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-rules-overview?view=graph-rest-beta#scope-and-limitations).
  Look at the activity of the alert or case. The actions that ran are also in the
  [`SOCHealth`](https://learn.microsoft.com/en-us/defender-xdr/sochealth-monitor-automation) table in
  advanced hunting. It is in preview, and a tenant may not have it yet.
- **A key is one rule in the whole tenant.** Two stacks with the same key manage the same rule. Each
  apply overwrites the other's, and removing the key from either stack deletes the rule for both. To
  move a rule or rename its key, see [moving a rule](#moving-a-rule).
- **To take over a rule that already exists, give its `id` exactly as Graph lists it.** To Graph the same
  GUID in capitals, or without its hyphens, is another id: the module then makes a second rule, and the
  first goes on running. The plan shows a rule to add either way, and not what is there now, so read it
  first with `GET security/automation/rules/{id}`. A `404` means that the `id` is not written as Graph has
  it. Everything in the rule is replaced. It is deleted when it leaves the configuration, even if Graph
  refused every change to it before then. To give up a take-over and keep the rule, take the rule out of
  the state first, with the command under [moving a rule](#moving-a-rule), and then take out its key.
- **A resource with `create_before_destroy` can read the `ids` output, but not the `automation_rules`
  output.** It must not name the module in `depends_on` either. Terraform gives that setting to everything
  such a resource depends on, so the module then writes a new rule before it deletes the old one. When both
  have the same id, as after renaming the key of a rule that has an `id`, the rule is gone and the apply
  reports success. The next plan shows it as a rule to add.
- **State** holds the rules as written, sensitive values too, and the user principal name or the object id of
  whoever created and last changed each one.

### Where the ids come from

Graph does not check that an id exists. It saves a rule with a wrong one without an error, and nothing
then shows that the rule does not work as meant. Copy each id from where it is listed.

| Input | Graph | Permission |
| ----- | ----- | ---------- |
| `case_status_id`, and `values` of `caseStatus` | `New` is `00000000-0000-0000-0000-000000000000`, `Open` is `11111111-1111-1111-1111-111111111111` and `Closed` is `22222222-2222-2222-2222-222222222222`, for either case type. `GET security/caseManagement/caseTypeConfigurations/{type}/statuses` lists them, with any that the tenant has added | `CaseManagement.Read.All` |
| `field_id`, and keys of `custom_fields` | `GET security/caseManagement/caseTypeConfigurations/{type}/customFields` | `CaseManagement.Read.All` |
| `sla_policy_id` | `GET security/caseManagement/caseTypeConfigurations/{type}/slaPolicies` | [`CaseManagement.Read.All`](https://learn.microsoft.com/en-us/graph/api/security-casemanagement-casetypeconfiguration-list-slapolicies?view=graph-rest-beta#permissions) |
| `playbook_id` | `GET security/automation/playbooks`, where the API is available. The playbook's `input` must be `alert` for an alert rule and `incidentCase` for a case rule. Logic Apps are [not listed](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-runplaybookactionpayload?view=graph-rest-beta). A playbook is [created disabled](https://learn.microsoft.com/en-us/defender-xdr/siem-defender-generate-playbooks): activate it in the portal | |
| `workspace_ids` | not in Graph. Use the workspace's customer id: `workspace_id` of `azurerm_log_analytics_workspace`. A tenant without a workspace uses `tenant_wide: true` | |
| `values` of `alertAnalyticRuleId`, `caseIncidentRelatedAnalyticRuleIds` and `caseIncidentCustomDetectionRuleIds` | Which id of a rule these hold is not documented | |

`{type}` is `incidentCase` for `Incident` and `genericCase` for `Default`. Graph saves a status that was
added for the other type without an error too. For a rule on both types, use one that is listed under both.

`assigned_to` is not checked either: Graph saves any text. A case takes
[an address](https://learn.microsoft.com/en-us/graph/api/security-casemanagement-case-update?view=graph-rest-beta),
such as `john.doe@contoso.com`.

### Removing rules

- **Destroy deletes the rules and nothing else.** It does not undo what a rule has done to an alert or
  a case.
- **Every rule that Graph took is deleted when it is removed**, also when the apply that wrote it failed
  or was cancelled.
- **To remove one rule, take its key out of the configuration and apply.** With `-target`, name the rule's
  delete and nothing else:
  `module.xdr_automation_rules.msgraph_resource_action.delete["raise_ransomware_cases"]`. With
  `msgraph_update_resource.this` in its place Terraform reports success and deletes nothing, and a
  `terraform destroy` with `terraform_data.id` deletes every rule. After a `terraform destroy` with one
  delete, take the key out before the next apply, or that apply makes the rule again. The next plan also
  shows the other rules as ones to add, and applying it writes them again as they are.
- **A rule that Graph does not have cannot be deleted.** Graph answers 404 to the `DELETE`, and the
  apply or the destroy fails. This happens to a rule deleted in the portal, to a new rule that Graph
  refused, and to one whose delete worked but whose answer was lost, as after a timeout. The other removals
  are still done, but no rule is added or changed until the 404 is cleared.

To clear a 404, take the rule's delete out of the state and run the same command again. The error gives
only the rule's id. The `Destroying...` line with that id shows the key:

```shell
terraform state rm 'module.xdr_automation_rules.msgraph_resource_action.delete["raise_ransomware_cases"]'
```

Windows PowerShell 5.1 drops the inner quotes of an address. There, write each one as `\"`.

Or put the rule back in the configuration and apply. One that was deleted in the portal is made again,
and one that Graph refused is made once what was wrong with it is corrected. It can then be removed like
any other.

When Graph refuses a first apply as a whole, for example because the permission is missing, none of the
rules exists. Once the reason is gone, the next apply works with nothing to clear. A destroy fails for
every rule until all the deletes are taken out:

```shell
terraform state rm module.xdr_automation_rules.msgraph_resource_action.delete
```

Do that only when Graph has none of the rules you are removing. One that it has would stay in Defender,
still running. The next apply puts back the deletes of the rules that stay in the configuration.

### Moving a rule

Moving a key alone deletes its rule, as [above](#before-you-use-it). So move the rule in the state too.

To another call of the module in the same configuration, move the key and add three `moved` blocks in
one change. Nothing is sent to Graph:

```hcl
moved {
  from = module.xdr_automation_rules.terraform_data.id["raise_ransomware_cases"]
  to   = module.case_rules.terraform_data.id["raise_ransomware_cases"]
}

moved {
  from = module.xdr_automation_rules.msgraph_update_resource.this["raise_ransomware_cases"]
  to   = module.case_rules.msgraph_update_resource.this["raise_ransomware_cases"]
}

moved {
  from = module.xdr_automation_rules.msgraph_resource_action.delete["raise_ransomware_cases"]
  to   = module.case_rules.msgraph_resource_action.delete["raise_ransomware_cases"]
}
```

All three are needed. Without the one for `msgraph_resource_action.delete` the rule is deleted, and the
apply still reports success. The next plan then shows it as a rule to add.

To rename a key and keep the rule, use the same three blocks with `module.xdr_automation_rules` on both
sides and the new key in each `to`. The id and the name in the portal come from the key when they are not
given. So give the rule its `id`, which the `ids` output shows, and the old key as its `display_name` if it
had none. Nothing is sent to Graph then either.

To another stack, first take the rule out of the old stack's state:

```shell
terraform state rm \
  'module.xdr_automation_rules.terraform_data.id["raise_ransomware_cases"]' \
  'module.xdr_automation_rules.msgraph_update_resource.this["raise_ransomware_cases"]' \
  'module.xdr_automation_rules.msgraph_resource_action.delete["raise_ransomware_cases"]'
```

In PowerShell, write that command on one line. Then remove the key there and add it to the new stack,
which updates the rule that Graph has. To stop managing a rule and leave it in Defender, do the same and
do not add it anywhere.

## What the beta API does

Seen on one tenant on 24 and 25 December 2026, by calling Graph directly and by running this module and
both examples. Each may change without notice.

| What Graph does | What you would see | What the module does |
| --------------- | ------------------ | -------------------- |
| Saves a rule with `create_case_tasks`, and Defender adds no task. Tried on new and changed generic cases and on a changed incident, where rules with other actions worked. The [documented example](https://learn.microsoft.com/en-us/graph/api/security-automation-rule-update?view=graph-rest-beta#examples) is for new incidents, which were not tried | A rule that is on and does nothing | Sends it as it is given. Try it on a case of your own before you count on it |
| Saves a rule whose playbook, case status, custom field, SLA policy or workspace does not exist | No error, and a rule that does not work as meant | Checks only that each id is a GUID. See [where the ids come from](#where-the-ids-come-from) |
| Refuses an expiry that has passed, with the answer it gives to anything wrong in a trigger: `Provide a supported trigger resource and event with valid expiration and schedule settings` | A `400` that does not say the time has passed, on any change to the rule. It cannot even be switched off | Warns, naming the rule. To change the rule, move its expiry on or take it out in the same apply. The rule then runs again, unless `enabled` is false too |
| Returns every time outside `conditions` in UTC with a `Z`, every priority in its own spelling, and the ids of workspaces and of the `custom_fields` to set in lower case with hyphens | A change on every plan | Takes those times only in that form and those ids only with their hyphens, and sends the ids and the priorities as Graph returns them |
| Takes categories, SLA statuses and product names only in its own spelling, and severities, priorities and alert statuses in any case | A `400` for `execution` or `microsoft sentinel` | Sends its spelling, whatever the case given |
| Refuses a field that one of the rule's case types does not have: `The property or action must apply to every selected Case subtype` | A `400` that does not say which case type | Refuses it at plan, with the `case_types` it needs |
| Reads a rule's id as plain text, so capitals and hyphens count | A second rule beside the one that was meant | Sends the `id` as it is given, and refuses two that are one GUID |
| Keeps the stored value of a field that a change leaves out | A removed field that stays | Sends every field, null or empty when not set |
| Refuses a `DELETE` without `If-Match` | `428` | Sends `If-Match: *`, which deletes whatever the version |
| Answers 404 to a `DELETE` of a rule it does not have | A removal that fails | Lets it fail. See [removing rules](#removing-rules) |

Not tested on a live tenant yet:

- Rules on new incidents and on alerts, and the properties that only those have.
- `run_playbook`, `update_alert` and `send_case_email` at work, and `update_case` with `assigned_to`,
  `custom_fields` or a field that only incidents have.
- That these are the rules the portal calls enhanced rules. Their triggers, case types, actions and expiry
  match.
- Whether a rule that changes a case starts itself again. It starts other rules.
- Which operators Graph takes for each type of custom field.
- That `workspace_ids` takes a workspace's customer id. It is documented as the workspace's GUID, and Graph
  saves any GUID without an error.
- Signing in as a user. There is a
  [delegated permission](https://learn.microsoft.com/en-us/graph/api/resources/security-automation-rules-overview?view=graph-rest-beta#permissions)
  of the same name, and the user also needs rights in Defender over what the rule covers: in the portal, the
  Unified RBAC permission Automation Rules, read and write. Whether the Azure CLI can get the Graph permission
  is not known.

## Examples

- [`examples/minimal`](./examples/minimal): one YAML file with one rule, which raises the priority of a new
  generic case with `urgent` in its name. It needs no ids, and is on.
- [`examples/complete`](./examples/complete): a folder of YAML with four rules, one file for each
  purpose: alert and case rules, groups, a change check and an expiry. They would change or email a real
  alert or case, and are off.

An example's keys are rules of your tenant like any other, and destroying the example deletes them.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `automation_rule_that_resolves_alerts_has_conditions` | `msgraph_update_resource` | Set conditions, so that the rule closes only the alerts it is meant for. With none it closes every new alert it covers. Leave this warning if that is meant (`match_all` in the Libre DevOps module). |
| `automation_rule_that_resolves_alerts_expires` | `msgraph_update_resource` | Set `expirationDateTime` in trigger (`expiration_date_time` in the Libre DevOps module), so that the rule does not go on closing alerts after the reason for it has passed. Without a time it never ends. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just` or `uv tool install rust-just`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just yaml` (the YAML files against the
schema; needs uv), `just policy` (the Terraform policies and their tests; needs tfpolicy), and
`just docs`. Releasing is also `just`: `just increment-release [patch|minor|major]` bumps, tags,
and publishes a GitHub release, and the Terraform Registry picks up the tag.

The tables of what Graph takes are in [`locals.tf`](./locals.tf), one line for each property or field,
and the schema repeats them. A test fails when the two differ.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_msgraph"></a> [msgraph](#requirement\_msgraph) | >= 0.6.0, < 1.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_msgraph"></a> [msgraph](#provider\_msgraph) | >= 0.6.0, < 1.0.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [msgraph_resource_action.delete](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/resource_action) | resource |
| [msgraph_update_resource.this](https://registry.terraform.io/providers/Microsoft/msgraph/latest/docs/resources/update_resource) | resource |
| [terraform_data.id](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | Microsoft Graph API version for every call. Automation rules are beta only, so the default is beta;<br/>move to v1.0 when Microsoft promotes the API. A rule's delete keeps the version the rule was created<br/>with, so changing this deletes nothing. | `string` | `"beta"` | no |
| <a name="input_automation_rules"></a> [automation\_rules](#input\_automation\_rules) | Automation rules, keyed by a stable name. The key gives the rule its id, a GUID worked out from the<br/>key, so one key is one rule in every tenant, and still the same rule after a lost state. Renaming a<br/>key deletes its rule and makes another: "Moving a rule" in the README shows how to keep it. Keys show in<br/>the plan, also when the rules are sensitive.<br/><br/>- display\_name: the rule's name in the portal, at most 200 characters. Default the key.<br/>- id: the GUID of a rule that already exists, written exactly as Graph lists it, to take the rule<br/>  over. Everything in it is replaced.<br/>- enabled: false keeps the rule but stops it running.<br/>- triggers\_on: alert or case.<br/>- triggers\_when: created, or for a case also updated.<br/>- expiration\_date\_time: when the rule stops running, in UTC and in this form: 2027-06-30T17:00:00Z.<br/>  Once it has passed, Graph refuses every change to the rule, enabled included, until the time is<br/>  moved on or taken out.<br/>- workspace\_ids: alert rules only. The Log Analytics workspaces whose alerts count, by their GUIDs,<br/>  with the hyphens.<br/>- tenant\_wide: alert rules only, in place of workspace\_ids. True takes alerts from every workspace.<br/>- case\_types: case rules only. Incident, Default (a generic case), or both.<br/>- conditions: what must be true for the action to run, at least one item unless match\_all is true.<br/>  Every item must match. An item is one check, or a group: any, where one of its items is enough, or<br/>  all, where every one must match. A group can hold groups only when it is an alert rule's one<br/>  condition, as Graph takes three levels.<br/>  A check has a property and the values to compare it with, using operator (default is). With change<br/>  it asks what an update did to the property instead: changed, changedFrom, changedTo, or added for<br/>  caseIncidentTags. field\_id is the custom field for caseCustomField, and sla\_policy\_id the policy<br/>  for caseSlaPolicyDictionary.<br/>- match\_all: true for a rule with no conditions, which acts on every alert or case it covers. It has<br/>  to be asked for because Terraform drops a key it does not know, so a misspelt conditions would<br/>  otherwise do the same.<br/>- action: exactly one of<br/>  - run\_playbook: starts the Defender playbook with this playbook\_id. Alert rules, and case rules for<br/>    Incident alone.<br/>  - update\_alert: sets the alert's status, classification and determination, and assigned\_to if<br/>    given. Alert rules.<br/>  - send\_case\_email: emails the case to recipients. Case rules.<br/>  - update\_case: sets the fields given on the case, adds tags, and tells<br/>    email\_notification\_recipients. classification, determination, severity, summary and tags need<br/>    case\_types to be Incident alone, closing\_notes and priority need Default alone, and<br/>    custom\_fields needs one or the other. custom\_fields is keyed by field id, with its hyphens, and<br/>    each entry has one of text, options, number and date\_time. Case rules.<br/>  - create\_case\_tasks: adds a list of 1 to 10 tasks to the case. Case rules. Defender was seen to<br/>    keep such a rule and add no task: see the README. | <pre>map(object({<br/>    display_name         = optional(string)<br/>    id                   = optional(string)<br/>    enabled              = optional(bool, true)<br/>    triggers_on          = string<br/>    triggers_when        = optional(string, "created")<br/>    expiration_date_time = optional(string)<br/>    workspace_ids        = optional(list(string), [])<br/>    tenant_wide          = optional(bool, false)<br/>    case_types           = optional(list(string), [])<br/>    # Terraform has no recursive types, so the three levels are written out: an item, an item in its<br/>    # group, and an item in a group in that group.<br/>    conditions = optional(list(object({<br/>      property      = optional(string)<br/>      operator      = optional(string)<br/>      values        = optional(list(string), [])<br/>      change        = optional(string)<br/>      field_id      = optional(string)<br/>      sla_policy_id = optional(string)<br/>      any = optional(list(object({<br/>        property      = optional(string)<br/>        operator      = optional(string)<br/>        values        = optional(list(string), [])<br/>        change        = optional(string)<br/>        field_id      = optional(string)<br/>        sla_policy_id = optional(string)<br/>        any = optional(list(object({<br/>          property      = optional(string)<br/>          operator      = optional(string)<br/>          values        = optional(list(string), [])<br/>          change        = optional(string)<br/>          field_id      = optional(string)<br/>          sla_policy_id = optional(string)<br/>        })))<br/>        all = optional(list(object({<br/>          property      = optional(string)<br/>          operator      = optional(string)<br/>          values        = optional(list(string), [])<br/>          change        = optional(string)<br/>          field_id      = optional(string)<br/>          sla_policy_id = optional(string)<br/>        })))<br/>      })))<br/>      all = optional(list(object({<br/>        property      = optional(string)<br/>        operator      = optional(string)<br/>        values        = optional(list(string), [])<br/>        change        = optional(string)<br/>        field_id      = optional(string)<br/>        sla_policy_id = optional(string)<br/>        any = optional(list(object({<br/>          property      = optional(string)<br/>          operator      = optional(string)<br/>          values        = optional(list(string), [])<br/>          change        = optional(string)<br/>          field_id      = optional(string)<br/>          sla_policy_id = optional(string)<br/>        })))<br/>        all = optional(list(object({<br/>          property      = optional(string)<br/>          operator      = optional(string)<br/>          values        = optional(list(string), [])<br/>          change        = optional(string)<br/>          field_id      = optional(string)<br/>          sla_policy_id = optional(string)<br/>        })))<br/>      })))<br/>    })), [])<br/>    match_all = optional(bool, false)<br/>    action = object({<br/>      run_playbook = optional(object({<br/>        playbook_id = optional(string)<br/>      }))<br/>      update_alert = optional(object({<br/>        status         = optional(string)<br/>        classification = optional(string)<br/>        determination  = optional(string)<br/>        assigned_to    = optional(string)<br/>      }))<br/>      send_case_email = optional(object({<br/>        recipients = optional(list(string), [])<br/>      }))<br/>      update_case = optional(object({<br/>        assigned_to    = optional(string)<br/>        case_status_id = optional(string)<br/>        classification = optional(string)<br/>        closing_notes  = optional(string)<br/>        custom_fields = optional(map(object({<br/>          text      = optional(string)<br/>          options   = optional(list(string))<br/>          number    = optional(number)<br/>          date_time = optional(string)<br/>        })), {})<br/>        description                   = optional(string)<br/>        determination                 = optional(string)<br/>        display_name                  = optional(string)<br/>        due_date_time                 = optional(string)<br/>        email_notification_recipients = optional(list(string), [])<br/>        priority                      = optional(string)<br/>        severity                      = optional(string)<br/>        summary                       = optional(string)<br/>        tags                          = optional(list(string), [])<br/>      }))<br/>      create_case_tasks = optional(list(object({<br/>        display_name  = optional(string)<br/>        description   = optional(string)<br/>        assigned_to   = optional(string)<br/>        priority      = optional(string, "medium")<br/>        status        = optional(string, "new")<br/>        due_date_time = optional(string)<br/>        closing_notes = optional(string)<br/>      })))<br/>    })<br/>  }))</pre> | `{}` | no |
| <a name="input_ignore_missing_property"></a> [ignore\_missing\_property](#input\_ignore\_missing\_property) | Whether a property the module sends counts as unchanged when Graph returns it as null or leaves it<br/>out. False, so that conditions, an expiry or a field that someone clears in the portal shows in the<br/>plan and is put back. What is not set here counts as unchanged either way. Set true if Graph drops<br/>something it was sent, which with false shows a change on every plan. | `bool` | `false` | no |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Regular expressions for answers from Graph to retry on, beyond the errors the provider always retries<br/>(408, 429 and 5xx). Null or an empty list retries only those. The provider tests them against every answer, one<br/>that worked included, with its address and body, so match the words of one error. A 404 cannot be one: it is how<br/>Graph says that a rule is gone. | `list(string)` | `null` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for each rule's create, read, update and delete, as Go durations such as 5m. Unset keys use<br/>the provider's defaults. A rule's delete keeps the timeout the rule was created with. A plan reads each<br/>rule with the read timeout of the last apply: if that proves too short, set a longer one and run<br/>terraform apply -refresh=false once. | <pre>object({<br/>    create = optional(string)<br/>    delete = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_automation_rules"></a> [automation\_rules](#output\_automation\_rules) | Every rule this module manages, by key: its id, display name and Graph address, and what Graph<br/>reports: when it was created and last changed, by whom, and its ETag, which changes with every edit.<br/>What Graph reports is known once the rule is applied. The map is as a finished apply leaves it: after<br/>one that failed it can still be the map from before. A resource with create\_before\_destroy must not read<br/>this, because a rule can then be deleted right after it was written: it can read ids. |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of rule key to its id, the GUID in its Graph address, as a finished apply leaves it: after one that<br/>failed it can name a rule that Graph does not have, or leave out one that is still there. |
<!-- END_TF_DOCS -->
