variable "api_version" {
  description = <<DESC
Microsoft Graph API version for every call. Automation rules are beta only, so the default is beta;
move to v1.0 when Microsoft promotes the API. A rule's delete keeps the version the rule was created
with, so changing this deletes nothing.
DESC
  type        = string
  default     = "beta"
  nullable    = false

  validation {
    condition     = contains(["beta", "v1.0"], var.api_version)
    error_message = "api_version must be beta or v1.0."
  }
}

variable "automation_rules" {
  description = <<DESC
Automation rules, keyed by a stable name. The key gives the rule its id, a GUID worked out from the
key, so one key is one rule in every tenant, and still the same rule after a lost state. Renaming a
key deletes its rule and makes another: "Moving a rule" in the README shows how to keep it. Keys show in
the plan, also when the rules are sensitive.

- display_name: the rule's name in the portal, at most 200 characters. Default the key.
- id: the GUID of a rule that already exists, written exactly as Graph lists it, to take the rule
  over. Everything in it is replaced.
- enabled: false keeps the rule but stops it running.
- triggers_on: alert or case.
- triggers_when: created, or for a case also updated.
- expiration_date_time: when the rule stops running, in UTC and in this form: 2027-06-30T17:00:00Z.
  Once it has passed, Graph refuses every change to the rule, enabled included, until the time is
  moved on or taken out.
- workspace_ids: alert rules only. The Log Analytics workspaces whose alerts count, by their GUIDs,
  with the hyphens.
- tenant_wide: alert rules only, in place of workspace_ids. True takes alerts from every workspace.
- case_types: case rules only. Incident, Default (a generic case), or both.
- conditions: what must be true for the action to run, at least one item unless match_all is true.
  Every item must match. An item is one check, or a group: any, where one of its items is enough, or
  all, where every one must match. A group can hold groups only when it is an alert rule's one
  condition, as Graph takes three levels.
  A check has a property and the values to compare it with, using operator (default is). With change
  it asks what an update did to the property instead: changed, changedFrom, changedTo, or added for
  caseIncidentTags. field_id is the custom field for caseCustomField, and sla_policy_id the policy
  for caseSlaPolicyDictionary.
- match_all: true for a rule with no conditions, which acts on every alert or case it covers. It has
  to be asked for because Terraform drops a key it does not know, so a misspelt conditions would
  otherwise do the same.
- action: exactly one of
  - run_playbook: starts the Defender playbook with this playbook_id. Alert rules, and case rules for
    Incident alone.
  - update_alert: sets the alert's status, classification and determination, and assigned_to if
    given. Alert rules.
  - send_case_email: emails the case to recipients. Case rules.
  - update_case: sets the fields given on the case, adds tags, and tells
    email_notification_recipients. classification, determination, severity, summary and tags need
    case_types to be Incident alone, closing_notes and priority need Default alone, and
    custom_fields needs one or the other. custom_fields is keyed by field id, with its hyphens, and
    each entry has one of text, options, number and date_time. Case rules.
  - create_case_tasks: adds a list of 1 to 10 tasks to the case. Case rules. Defender was seen to
    keep such a rule and add no task: see the README.
DESC
  type = map(object({
    display_name         = optional(string)
    id                   = optional(string)
    enabled              = optional(bool, true)
    triggers_on          = string
    triggers_when        = optional(string, "created")
    expiration_date_time = optional(string)
    workspace_ids        = optional(list(string), [])
    tenant_wide          = optional(bool, false)
    case_types           = optional(list(string), [])
    # Terraform has no recursive types, so the three levels are written out: an item, an item in its
    # group, and an item in a group in that group.
    conditions = optional(list(object({
      property      = optional(string)
      operator      = optional(string)
      values        = optional(list(string), [])
      change        = optional(string)
      field_id      = optional(string)
      sla_policy_id = optional(string)
      any = optional(list(object({
        property      = optional(string)
        operator      = optional(string)
        values        = optional(list(string), [])
        change        = optional(string)
        field_id      = optional(string)
        sla_policy_id = optional(string)
        any = optional(list(object({
          property      = optional(string)
          operator      = optional(string)
          values        = optional(list(string), [])
          change        = optional(string)
          field_id      = optional(string)
          sla_policy_id = optional(string)
        })))
        all = optional(list(object({
          property      = optional(string)
          operator      = optional(string)
          values        = optional(list(string), [])
          change        = optional(string)
          field_id      = optional(string)
          sla_policy_id = optional(string)
        })))
      })))
      all = optional(list(object({
        property      = optional(string)
        operator      = optional(string)
        values        = optional(list(string), [])
        change        = optional(string)
        field_id      = optional(string)
        sla_policy_id = optional(string)
        any = optional(list(object({
          property      = optional(string)
          operator      = optional(string)
          values        = optional(list(string), [])
          change        = optional(string)
          field_id      = optional(string)
          sla_policy_id = optional(string)
        })))
        all = optional(list(object({
          property      = optional(string)
          operator      = optional(string)
          values        = optional(list(string), [])
          change        = optional(string)
          field_id      = optional(string)
          sla_policy_id = optional(string)
        })))
      })))
    })), [])
    match_all = optional(bool, false)
    action = object({
      run_playbook = optional(object({
        playbook_id = optional(string)
      }))
      update_alert = optional(object({
        status         = optional(string)
        classification = optional(string)
        determination  = optional(string)
        assigned_to    = optional(string)
      }))
      send_case_email = optional(object({
        recipients = optional(list(string), [])
      }))
      update_case = optional(object({
        assigned_to    = optional(string)
        case_status_id = optional(string)
        classification = optional(string)
        closing_notes  = optional(string)
        custom_fields = optional(map(object({
          text      = optional(string)
          options   = optional(list(string))
          number    = optional(number)
          date_time = optional(string)
        })), {})
        description                   = optional(string)
        determination                 = optional(string)
        display_name                  = optional(string)
        due_date_time                 = optional(string)
        email_notification_recipients = optional(list(string), [])
        priority                      = optional(string)
        severity                      = optional(string)
        summary                       = optional(string)
        tags                          = optional(list(string), [])
      }))
      create_case_tasks = optional(list(object({
        display_name  = optional(string)
        description   = optional(string)
        assigned_to   = optional(string)
        priority      = optional(string, "medium")
        status        = optional(string, "new")
        due_date_time = optional(string)
        closing_notes = optional(string)
      })))
    })
  }))
  default  = {}
  nullable = false

  # An entry left empty in YAML is null, and nothing in it can be checked. The rest is checked in
  # locals.tf, which finds every problem at once.
  validation {
    condition = alltrue([for rule in values(var.automation_rules) : rule != null && rule.triggers_on != null && rule.action != null])
    error_message = "Each automation_rules entry needs at least triggers_on and an action. Missing from: ${join(", ", nonsensitive([
      for key, rule in var.automation_rules : key if rule == null || rule.triggers_on == null || rule.action == null
    ]))}."
  }
}

variable "ignore_missing_property" {
  description = <<DESC
Whether a property the module sends counts as unchanged when Graph returns it as null or leaves it
out. False, so that conditions, an expiry or a field that someone clears in the portal shows in the
plan and is put back. What is not set here counts as unchanged either way. Set true if Graph drops
something it was sent, which with false shows a change on every plan.
DESC
  type        = bool
  default     = false
  nullable    = false
}

variable "retry_error_message_regex" {
  description = <<DESC
Regular expressions for answers from Graph to retry on, beyond the errors the provider always retries
(408, 429 and 5xx). Null or an empty list retries only those. The provider tests them against every answer, one
that worked included, with its address and body, so match the words of one error. A 404 cannot be one: it is how
Graph says that a rule is gone.
DESC
  type        = list(string)
  default     = null

  validation {
    # regexall fails on a null and on something that is not a regular expression. (?m) because the text holds
    # several answers, and ^ has to match where each of them starts.
    condition = alltrue([
      for expression in coalesce(var.retry_error_message_regex, []) : try(length(regexall("(?m)${expression}", local.answers_not_to_retry)) == 0, false)
    ])
    error_message = "One of retry_error_message_regex is not a regular expression, or also matches an answer that worked or a 404, which is how Graph says that a rule is gone. The provider would then send that call again until its timeout. Match the words of one error, such as \"temporarily unavailable\"."
  }
}

variable "timeouts" {
  description = <<DESC
Timeouts for each rule's create, read, update and delete, as Go durations such as 5m. Unset keys use
the provider's defaults. A rule's delete keeps the timeout the rule was created with. A plan reads each
rule with the read timeout of the last apply: if that proves too short, set a longer one and run
terraform apply -refresh=false once.
DESC
  type = object({
    create = optional(string)
    delete = optional(string)
    read   = optional(string)
    update = optional(string)
  })
  default  = {}
  nullable = false
}
