# Tests with a mocked msgraph provider: no cloud, no credentials. They pin the whole body each rule
# sends, the ids and addresses, how a delete is made, and every refusal and warning, word for word.
# format("%0201d", 0) is text of 201 characters.

mock_provider "msgraph" {}

# What Graph would answer, for the runs that apply.
override_resource {
  target = msgraph_update_resource.this
  values = {
    output = {
      created_at = "2026-12-14T09:00:00.1234567Z"
      created_by = "analyst@example.com"
      etag       = "\"9c5d9e37-0000-0000-0000-000000000001\""
      updated_at = "2026-12-14T10:00:00.1234567Z"
      updated_by = "99999999-9999-9999-9999-999999999999"
    }
  }
}

run "nothing_without_input" {
  command = plan

  assert {
    condition     = length(msgraph_update_resource.this) + length(msgraph_resource_action.delete) + length(terraform_data.id) == 0
    error_message = "With no rules, nothing should be created."
  }

  assert {
    condition     = length(output.ids) == 0 && length(output.automation_rules) == 0
    error_message = "With no rules, the outputs should be empty."
  }
}

run "null_rules_are_none" {
  command = plan

  variables {
    automation_rules = null
  }

  assert {
    condition     = length(msgraph_update_resource.this) == 0
    error_message = "A null map should count as one that was not given."
  }
}

# A wrapper that passes on its own optional inputs gives null for those nobody set, and so does a key
# left empty in YAML.
run "null_means_the_default" {
  command = plan

  variables {
    api_version               = null
    ignore_missing_property   = null
    retry_error_message_regex = null
    timeouts                  = null
    automation_rules = {
      tasks = {
        display_name         = null
        id                   = null
        enabled              = null
        triggers_on          = "case"
        triggers_when        = null
        expiration_date_time = null
        workspace_ids        = null
        tenant_wide          = null
        case_types           = ["Incident"]
        conditions           = null
        match_all            = true
        action = {
          run_playbook    = null
          update_alert    = null
          send_case_email = null
          update_case     = null
          create_case_tasks = [
            { display_name = "Look", description = null, assigned_to = null, priority = null, status = null, due_date_time = null, closing_notes = null },
          ]
        }
      }
      update = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          update_case = { description = "Seen", custom_fields = null, email_notification_recipients = null, tags = null }
        }
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].api_version == "beta" && msgraph_update_resource.this["tasks"].ignore_missing_property == false && msgraph_update_resource.this["tasks"].retry == null && alltrue([for timeout in msgraph_update_resource.this["tasks"].timeouts : timeout == null])
    error_message = "A null input should count as one that was not given."
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].body.displayName == "tasks" && jsonencode(msgraph_update_resource.this["tasks"].body.trigger) == jsonencode({ expirationDateTime = null, isEnabled = true, triggersOn = "case", triggersWhen = "created" }) && msgraph_update_resource.this["tasks"].body.action.actionRequestPayload.tasks[0].priority == "medium" && msgraph_update_resource.this["tasks"].body.action.actionRequestPayload.tasks[0].status == "new"
    error_message = "A null in a rule should count as a key that was not given."
  }

  assert {
    condition     = jsonencode([for list in ["customFields", "emailNotificationRecipients", "tags"] : msgraph_update_resource.this["update"].body.action.actionRequestPayload[list]]) == "[[],[],[]]"
    error_message = "A null list should be sent as an empty one, which Graph takes and null it does not."
  }
}

run "sends_the_whole_rule" {
  variables {
    automation_rules = {
      triage = {
        display_name  = "Run triage playbook on high-severity alerts"
        triggers_on   = "alert"
        workspace_ids = ["11111111-1111-1111-1111-111111111111"]
        conditions    = [{ property = "alertSeverity", values = ["High"] }]
        action        = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      tasks = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          create_case_tasks = [
            { display_name = "Review related alerts", priority = "high" },
            { display_name = "Record initial findings" },
          ]
        }
      }
    }
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["triage"].body) == jsonencode({
      displayName = "Run triage playbook on high-severity alerts"
      trigger     = { isEnabled = true, expirationDateTime = null, triggersOn = "alert", triggersWhen = "created" }
      conditions = {
        "@odata.type"  = "#microsoft.graph.security.automation.propertyCondition"
        property       = "alertSeverity"
        operator       = "is"
        propertyValues = ["High"]
      }
      action = {
        actionProviderType = "microsoft"
        actionType         = "runPlaybook"
        actionRequestPayload = {
          "@odata.type" = "#microsoft.graph.security.automation.runPlaybookActionPayload"
          playbookId    = "22222222-2222-2222-2222-222222222222"
        }
      }
      scopes = ["11111111-1111-1111-1111-111111111111"]
    })
    error_message = "One check should be the root of the conditions by itself, and an unset expiry an explicit null."
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["tasks"].body) == jsonencode({
      displayName = "tasks"
      trigger     = { isEnabled = true, expirationDateTime = null, triggersOn = "case", triggersWhen = "created" }
      conditions = {
        "@odata.type"  = "#microsoft.graph.security.automation.propertyCondition"
        property       = "caseType"
        operator       = "is"
        propertyValues = ["Incident"]
      }
      action = {
        actionProviderType = "microsoft"
        actionType         = "createCaseTasks"
        actionRequestPayload = {
          "@odata.type" = "#microsoft.graph.security.automation.createCaseTasksActionPayload"
          tasks = [
            { displayName = "Review related alerts", description = null, assignedTo = null, priority = "high", status = "new", dueDateTime = null, closingNotes = null },
            { displayName = "Record initial findings", description = null, assignedTo = null, priority = "medium", status = "new", dueDateTime = null, closingNotes = null },
          ]
        }
      }
      scopes = []
    })
    error_message = "A case rule should carry its case type as a check, take its key as its name, and send null for a task's unset fields, so that one filled in by hand shows as a change."
  }

  # The ids are written out, not worked out again: changing how the module derives an id would delete
  # and recreate every deployed rule, so this must fail if anyone does.
  assert {
    condition     = output.ids == { tasks = "8cc27eea-8f1c-5ed7-bf51-a5ad3b2db3ed", triage = "81f57f47-f88a-56e2-afc2-13faf0f58f5a" }
    error_message = "A rule's id should be the GUID worked out from its key."
  }

  assert {
    condition     = alltrue([for key, rule in msgraph_update_resource.this : rule.url == "security/automation/rules/${output.ids[key]}" && rule.api_version == "beta" && rule.update_method == "PATCH" && !rule.ignore_missing_property])
    error_message = "Every rule should be written with PATCH to its own address on Graph beta, and a value cleared in the portal should count as a change."
  }

  assert {
    condition     = toset(keys(msgraph_resource_action.delete)) == toset(["tasks", "triage"]) && alltrue([for key, delete in msgraph_resource_action.delete : delete.resource_url == msgraph_update_resource.this[key].url && delete.method == "DELETE" && delete.when == "destroy" && jsonencode(delete.headers) == jsonencode({ "If-Match" = "*" })])
    error_message = "Every rule should have a DELETE to its own address on destroy, with If-Match."
  }

  # The mocked answer is given without asking, so what the module asks for is pinned here.
  assert {
    condition = alltrue([for rule in msgraph_update_resource.this : rule.response_export_values == tomap({
      created_at = "createdDateTime"
      created_by = "createdBy.userPrincipalName || createdBy.name || createdBy.objectId"
      etag       = "eTag"
      updated_at = "lastModifiedDateTime"
      updated_by = "lastModifiedBy.userPrincipalName || lastModifiedBy.name || lastModifiedBy.objectId"
    })])
    error_message = "What the outputs report should come from Graph's own properties."
  }

  assert {
    condition = output.automation_rules["tasks"] == {
      created_at   = "2026-12-14T09:00:00.1234567Z"
      created_by   = "analyst@example.com"
      display_name = "tasks"
      etag         = "\"9c5d9e37-0000-0000-0000-000000000001\""
      id           = "8cc27eea-8f1c-5ed7-bf51-a5ad3b2db3ed"
      updated_at   = "2026-12-14T10:00:00.1234567Z"
      updated_by   = "99999999-9999-9999-9999-999999999999"
      url          = "security/automation/rules/8cc27eea-8f1c-5ed7-bf51-a5ad3b2db3ed"
    }
    error_message = "The output should give each rule's id, name and address, and what Graph reports."
  }
}

# The state of the run before is still there, so this changes the settings of rules that exist.
run "settings_change_without_a_delete" {
  variables {
    api_version               = "v1.0"
    ignore_missing_property   = true
    retry_error_message_regex = ["temporarily unavailable"]
    timeouts                  = { create = "6m", read = "2m", update = "7m", delete = "8m" }
    automation_rules = {
      tasks = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { create_case_tasks = [{ display_name = "Review related alerts" }] }
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].api_version == "v1.0" && msgraph_update_resource.this["tasks"].ignore_missing_property
    error_message = "api_version and ignore_missing_property should reach the rule."
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].retry.error_message_regex == tolist(["temporarily unavailable"])
    error_message = "retry_error_message_regex should reach the rule."
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].timeouts == { create = "6m", delete = "8m", read = "2m", update = "7m" }
    error_message = "timeouts should reach the rule."
  }

  assert {
    condition     = msgraph_resource_action.delete["tasks"].api_version == "beta" && msgraph_resource_action.delete["tasks"].retry == null && msgraph_resource_action.delete["tasks"].timeouts.delete == null
    error_message = "A rule's delete should keep the settings the rule was created with: replacing it would delete the rule."
  }
}

run "a_new_rule_takes_the_settings_with_its_delete" {
  command = plan

  variables {
    api_version               = "v1.0"
    retry_error_message_regex = ["temporarily unavailable"]
    timeouts                  = { create = "6m", delete = "8m" }
    automation_rules = {
      new = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { create_case_tasks = [{ display_name = "Review related alerts" }] }
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.this["new"].api_version == "v1.0" && msgraph_resource_action.delete["new"].api_version == "v1.0"
    error_message = "A rule should be deleted on the API version it was written with."
  }

  assert {
    condition     = msgraph_resource_action.delete["new"].retry.error_message_regex == tolist(["temporarily unavailable"]) && msgraph_resource_action.delete["new"].timeouts == { create = "6m", delete = "8m" }
    error_message = "retry_error_message_regex and timeouts should reach the delete of a new rule."
  }
}

run "takes_over_a_rule_by_its_id" {
  command = plan

  variables {
    automation_rules = {
      portal = {
        id                   = "A1B2C3D400054F009ABC000000000005"
        enabled              = false
        expiration_date_time = "2099-06-30T17:00:00Z"
        triggers_on          = "alert"
        workspace_ids        = ["AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", "11111111-1111-1111-1111-111111111111"]
        match_all            = true
        action               = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
    }
  }

  assert {
    condition     = msgraph_update_resource.this["portal"].url == "security/automation/rules/A1B2C3D400054F009ABC000000000005" && output.ids["portal"] == "A1B2C3D400054F009ABC000000000005"
    error_message = "An id given should be used as it was given, since Graph gives it back that way."
  }

  assert {
    condition     = msgraph_update_resource.this["portal"].body.trigger == { isEnabled = false, expirationDateTime = "2099-06-30T17:00:00Z", triggersOn = "alert", triggersWhen = "created" }
    error_message = "enabled and expiration_date_time should reach the trigger."
  }

  assert {
    condition     = jsonencode(msgraph_update_resource.this["portal"].body.conditions) == "null" && jsonencode(msgraph_update_resource.this["portal"].body.scopes) == jsonencode(["aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "11111111-1111-1111-1111-111111111111"])
    error_message = "No conditions should be an explicit null, and workspaces should go in lower case, in the order given."
  }
}

run "builds_the_condition_tree" {
  command = plan

  variables {
    automation_rules = {
      lone_group = {
        triggers_on = "alert"
        tenant_wide = true
        conditions = [{
          any = [
            { property = "alertTitle", operator = "contains", values = ["ransom", "wiper"] },
            { all = [{ property = "alertSeverity", values = ["high"] }, { property = "alertStatus", operator = "isNot", values = ["RESOLVED"] }] },
          ]
        }]
        action = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      lone_group_the_other_way = {
        triggers_on = "alert"
        tenant_wide = true
        conditions = [{
          all = [
            { any = [{ property = "alertSeverity", values = ["High"] }, { property = "alertSeverity", values = ["Medium"] }] },
            { property = "alertTitle", operator = "contains", values = ["ransom"] },
          ]
        }]
        action = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      changes = {
        triggers_on   = "case"
        triggers_when = "updated"
        case_types    = ["Default"]
        conditions = [
          { property = "casePriority", change = "changedTo", values = ["VERYLOW"] },
          { property = "caseAssignedTo", change = "changed" },
          { all = [{ property = "caseCustomField", field_id = "33333333-3333-3333-3333-333333333333", change = "changedFrom", values = ["3"] }] },
          { property = "caseSlaPolicyDictionary", sla_policy_id = "55555555-5555-5555-5555-555555555555", change = "changedTo", values = ["atRisk"] },
          { property = "caseCustomField", field_id = "33333333-3333-3333-3333-333333333333", operator = "isAfter", values = ["2027-06-30"] },
        ]
        action = { send_case_email = { recipients = ["soc@example.com"] } }
      }
      lists = {
        triggers_on   = "case"
        triggers_when = "updated"
        case_types    = ["Incident"]
        conditions = [
          { property = "caseIncidentCategories", operator = "isAnyOf", values = ["credentialaccess"] },
          { property = "caseAlertProductName", operator = "isNoneOf", values = ["microsoft sentinel", "Microsoft Defender for IoT"] },
          { property = "caseIncidentTags", change = "added" },
        ]
        action = { send_case_email = { recipients = ["soc@example.com"] } }
      }
    }
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["lone_group"].body.conditions) == jsonencode({
      "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
      operator      = "or"
      innerConditions = [
        { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertTitle", operator = "contains", propertyValues = ["ransom", "wiper"] },
        {
          "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
          operator      = "and"
          innerConditions = [
            { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertSeverity", operator = "is", propertyValues = ["High"] },
            { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertStatus", operator = "isNot", propertyValues = ["Resolved"] },
          ]
        },
      ]
    })
    error_message = "A lone group should be the root, with any as or, all as and, and names in Graph's spelling."
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["lone_group_the_other_way"].body.conditions) == jsonencode({
      "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
      operator      = "and"
      innerConditions = [
        {
          "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
          operator      = "or"
          innerConditions = [
            { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertSeverity", operator = "is", propertyValues = ["High"] },
            { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertSeverity", operator = "is", propertyValues = ["Medium"] },
          ]
        },
        { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "alertTitle", operator = "contains", propertyValues = ["ransom"] },
      ]
    })
    error_message = "Each group should keep its own operator, an any inside an all included."
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["changes"].body.conditions) == jsonencode({
      "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
      operator      = "and"
      innerConditions = [
        { "@odata.type" = "#microsoft.graph.security.automation.propertyCondition", property = "caseType", operator = "is", propertyValues = ["Default"] },
        { "@odata.type" = "#microsoft.graph.security.automation.propertyChangedCondition", property = "casePriority", operator = "is", changeType = "changedTo", propertyValues = ["veryLow"] },
        { "@odata.type" = "#microsoft.graph.security.automation.propertyChangedCondition", property = "caseAssignedTo", operator = "is", changeType = "changed", propertyValues = [] },
        {
          "@odata.type" = "#microsoft.graph.security.automation.groupCondition"
          operator      = "and"
          innerConditions = [
            { "@odata.type" = "#microsoft.graph.security.automation.propertyDynamicChangedCondition", property = "caseCustomField", operator = "is", propertyPath = "33333333-3333-3333-3333-333333333333.value", changeType = "changedFrom", propertyValues = ["3"] },
          ]
        },
        { "@odata.type" = "#microsoft.graph.security.automation.propertyDynamicChangedCondition", property = "caseSlaPolicyDictionary", operator = "is", propertyPath = "55555555-5555-5555-5555-555555555555.status", changeType = "changedTo", propertyValues = ["AtRisk"] },
        { "@odata.type" = "#microsoft.graph.security.automation.propertyDynamicCondition", property = "caseCustomField", operator = "isAfter", propertyPath = "33333333-3333-3333-3333-333333333333.value", propertyValues = ["2027-06-30"] },
      ]
    })
    error_message = "Several items should go in a group that needs them all, the case type first, each with the type and path its property needs."
  }

  assert {
    condition = jsonencode(slice(msgraph_update_resource.this["lists"].body.conditions.innerConditions, 1, 4)) == jsonencode([
      { "@odata.type" = "#microsoft.graph.security.automation.propertyArrayCondition", property = "caseIncidentCategories", operator = "isAnyOf", propertyValues = ["CredentialAccess"] },
      { "@odata.type" = "#microsoft.graph.security.automation.propertyArrayCondition", property = "caseAlertProductName", operator = "isNoneOf", propertyValues = ["Microsoft Sentinel", "Microsoft Defender for IoT"] },
      { "@odata.type" = "#microsoft.graph.security.automation.propertyArrayChangedCondition", property = "caseIncidentTags", operator = "is", changeType = "added" },
    ])
    error_message = "A list should be checked with the array conditions, and an added tag should send no values."
  }

  assert {
    condition     = { for key, rule in msgraph_update_resource.this : key => rule.body.trigger.triggersWhen } == { changes = "updated", lists = "updated", lone_group = "created", lone_group_the_other_way = "created" }
    error_message = "triggers_when should reach the trigger."
  }
}

run "sends_every_field_of_an_action" {
  command = plan

  variables {
    automation_rules = {
      update_alert = {
        triggers_on = "alert"
        tenant_wide = true
        match_all   = true
        action      = { update_alert = { status = "resolved", classification = "falsePositive", determination = "notMalicious" } }
      }
      email = {
        triggers_on = "case"
        case_types  = ["Default", "Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = ["soc@example.com", "lead@example.com"] } }
      }
      update_default_cases = {
        triggers_on = "case"
        case_types  = ["Default"]
        match_all   = true
        action = {
          update_case = {
            assigned_to    = "soc@example.com"
            case_status_id = "88888888-8888-8888-8888-888888888888"
            closing_notes  = "Closed by a rule."
            custom_fields = {
              "33333333-3333-3333-3333-333333333333" = { text = "UK" }
              "44444444-4444-4444-4444-444444444444" = { options = ["One", "Two"] }
              "55555555-5555-5555-5555-555555555555" = { number = 0 }
              "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE" = { date_time = "2099-06-30T17:00:00Z" }
            }
            description                   = ""
            display_name                  = "Renamed"
            due_date_time                 = "2099-06-30T17:00:00Z"
            email_notification_recipients = ["soc@example.com"]
            priority                      = "critical"
          }
        }
      }
      update_incidents = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { update_case = { classification = "truePositive", determination = "apt", severity = "high", summary = "Seen before.", tags = ["late", "Escalated"] } }
      }
      task = {
        triggers_on = "case"
        case_types  = ["Default"]
        match_all   = true
        action = {
          create_case_tasks = [{
            display_name  = "Look"
            description   = "At the case."
            assigned_to   = "soc@example.com"
            priority      = "low"
            status        = "inProgress"
            due_date_time = "2099-06-30T17:00:00Z"
            closing_notes = "Looked."
          }]
        }
      }
    }
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["update_alert"].body.action) == jsonencode({
      actionProviderType = "microsoft"
      actionType         = "updateAlert"
      actionRequestPayload = {
        "@odata.type"  = "#microsoft.graph.security.automation.updateAlertActionPayload"
        assignedTo     = null
        classification = "falsePositive"
        determination  = "notMalicious"
        status         = "resolved"
      }
    })
    error_message = "update_alert should send every field, with null for the one not set."
  }

  assert {
    condition = jsonencode([msgraph_update_resource.this["email"].body.action, msgraph_update_resource.this["email"].body.conditions.propertyValues]) == jsonencode([
      {
        actionProviderType = "microsoft"
        actionType         = "sendCaseEmail"
        actionRequestPayload = {
          "@odata.type" = "#microsoft.graph.security.automation.sendCaseEmailActionPayload"
          recipients    = ["soc@example.com", "lead@example.com"]
        }
      },
      ["Default", "Incident"],
    ])
    error_message = "send_case_email should send its recipients in order, for both case types."
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["update_default_cases"].body.action.actionRequestPayload) == jsonencode({
      "@odata.type"  = "#microsoft.graph.security.automation.updateCaseActionPayload"
      assignedTo     = "soc@example.com"
      caseStatusId   = "88888888-8888-8888-8888-888888888888"
      classification = null
      closingNotes   = "Closed by a rule."
      customFields = [
        { "@odata.type" = "#microsoft.graph.security.automation.customFieldString", fieldId = "33333333-3333-3333-3333-333333333333", value = "UK" },
        { "@odata.type" = "#microsoft.graph.security.automation.customFieldOptions", fieldId = "44444444-4444-4444-4444-444444444444", values = ["One", "Two"] },
        { "@odata.type" = "#microsoft.graph.security.automation.customFieldNumber", fieldId = "55555555-5555-5555-5555-555555555555", value = 0 },
        { "@odata.type" = "#microsoft.graph.security.automation.customFieldDateTime", fieldId = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", valueDateTime = "2099-06-30T17:00:00Z" },
      ]
      description                 = ""
      determination               = null
      displayName                 = "Renamed"
      dueDateTime                 = "2099-06-30T17:00:00Z"
      emailNotificationRecipients = ["soc@example.com"]
      priority                    = "critical"
      severity                    = null
      summary                     = null
      tags                        = []
    })
    error_message = "update_case should send every field: null or an empty list for what is not set, which clears it in Graph. A custom field's id should go in lower case, as Graph gives it back."
  }

  assert {
    condition = jsonencode({ for field, value in msgraph_update_resource.this["update_incidents"].body.action.actionRequestPayload : field => value if value != null }) == jsonencode({
      "@odata.type"               = "#microsoft.graph.security.automation.updateCaseActionPayload"
      classification              = "truePositive"
      customFields                = []
      determination               = "apt"
      emailNotificationRecipients = []
      severity                    = "high"
      summary                     = "Seen before."
      tags                        = ["late", "Escalated"]
    })
    error_message = "The fields of an incident should reach the payload."
  }

  assert {
    condition = jsonencode(msgraph_update_resource.this["task"].body.action.actionRequestPayload.tasks) == jsonencode([{
      assignedTo   = "soc@example.com"
      closingNotes = "Looked."
      description  = "At the case."
      displayName  = "Look"
      dueDateTime  = "2099-06-30T17:00:00Z"
      priority     = "low"
      status       = "inProgress"
    }])
    error_message = "Every field of a task should reach Graph."
  }
}

# One plan reports every problem the configuration settles by itself.
run "refuses_what_a_rule_cannot_be" {
  command = plan

  variables {
    automation_rules = {
      a_trigger = { triggers_on = "incident", triggers_when = "deleted", match_all = true, action = {} }
      b_alert = {
        triggers_on   = "alert"
        triggers_when = "updated"
        tenant_wide   = true
        case_types    = ["Incident"]
        conditions = [
          { property = "alertSeverty", values = ["High"] },
          { property = "caseStatus", values = ["88888888-8888-8888-8888-888888888888"] },
          { property = "alertTitle", values = ["ransom"] },
          { property = "alertSeverity", operator = "is", change = "changedTo", values = ["High"] },
          { any = [{ all = [{ property = "alertSeverity", values = ["High"] }] }] },
          { any = [], property = "alertSeverity" },
          {},
          null,
        ]
        action = { create_case_tasks = [{ display_name = "Look" }] }
      }
      c_case = {
        triggers_on   = "case"
        triggers_when = "updated"
        tenant_wide   = true
        case_types    = ["Incident", "Default"]
        conditions = [
          { property = "caseType", values = ["Incident"] },
          { property = "caseIncidentLastModifiedBy", values = ["x"] },
          { property = "casePriority", values = ["high"] },
          { property = "caseSlaPolicyDictionary", sla_policy_id = "55555555-5555-5555-5555-555555555555", values = ["Breached"] },
          { property = "caseSlaPolicyDictionary", sla_policy_id = "55555555-5555-5555-5555-555555555555", change = "changed" },
          { property = "caseStatus", operator = "isNot", change = "changed" },
        ]
        action = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" }, send_case_email = { recipients = ["soc@example.com"] } }
      }
      d_change = {
        triggers_on = "case"
        case_types  = ["Default", "Default"]
        conditions  = [{ property = "caseStatus", change = "changed" }]
        action      = { create_case_tasks = [] }
      }
      e_alert_fields = {
        triggers_on = "alert"
        tenant_wide = true
        match_all   = true
        action      = { update_alert = { status = "closed", classification = "truePositive" } }
      }
      f_case_fields = {
        triggers_on = "case"
        case_types  = ["Default"]
        match_all   = true
        action      = { update_case = { classification = "falsePositive", determination = "apt", priority = "urgent", severity = "critical" } }
      }
      g_tasks = {
        triggers_on = "case"
        case_types  = ["Default"]
        match_all   = true
        action      = { create_case_tasks = [{ display_name = "Look", priority = "critical", status = "done" }, null] }
      }
      # Terraform drops the misspelt key, and the rule is left without conditions.
      h_misspelt_conditions = {
        triggers_on = "alert"
        tenant_wide = true
        condition   = [{ property = "alertSeverity", values = ["High"] }]
        action      = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      i_all_and_some = {
        triggers_on = "alert"
        tenant_wide = true
        match_all   = true
        conditions  = [{ property = "alertSeverity", values = ["High"] }]
        action      = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      # Terraform drops the group on the fourth level, where the module's type has none.
      j_fourth_level = {
        triggers_on = "alert"
        tenant_wide = true
        conditions  = [{ any = [{ all = [{ any = [{ property = "alertSeverity", values = ["High"] }] }] }] }]
        action      = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      k_empty_case_type = {
        triggers_on = "case"
        case_types  = ["Incident", null]
        match_all   = true
        action      = { create_case_tasks = [{ display_name = "Look" }] }
      }
    }
  }

  # Each rule has checks of its own, so a value not known yet in one rule hides nothing in another.
  expect_failures = [terraform_data.id]

  assert {
    condition = join("\n", flatten(values(local.violations))) == join("\n", [
      "automation_rules[\"a_trigger\"].triggers_on: must be alert or case. An alert rule also needs workspace_ids or tenant_wide, and a case rule case_types",
      "automation_rules[\"a_trigger\"].triggers_when: must be created or updated",
      "automation_rules[\"a_trigger\"].action: must be exactly one of create_case_tasks, run_playbook, send_case_email, update_alert, update_case, and has none",
      "automation_rules[\"b_alert\"].triggers_when: must be created for an alert rule: only a case can trigger a rule when it is updated",
      "automation_rules[\"b_alert\"].case_types: is for case rules: an alert rule takes workspace_ids or tenant_wide",
      "automation_rules[\"b_alert\"].conditions[0].property: alertSeverty is not a property a rule can check: the README lists them",
      "automation_rules[\"b_alert\"].conditions[4].any[0]: is a group in a group, one level more than the three Graph takes, counting the list of conditions. Only an alert rule whose one condition is a group has room: split the rule",
      "automation_rules[\"b_alert\"].conditions[5]: must be one check, with a property, or one group, with any or all and nothing else",
      "automation_rules[\"b_alert\"].conditions[5]: must have at least one item in its group",
      "automation_rules[\"b_alert\"].conditions[6]: must be one check, with a property, or one group, with any or all and nothing else",
      "automation_rules[\"b_alert\"].conditions[7]: must be one check, with a property, or one group, with any or all and nothing else",
      "automation_rules[\"b_alert\"].conditions[1].property: caseStatus is for rules with triggers_on set to case. Set that if the rest of the rule allows it, or give this check a rule of its own",
      "automation_rules[\"b_alert\"].conditions[2].operator: must be one of contains, doesNotContain for alertTitle, not is",
      "automation_rules[\"b_alert\"].conditions[3].change: must be left out: Graph does not report a change of alertSeverity",
      "automation_rules[\"b_alert\"].action.create_case_tasks: is for rules with triggers_on set to case. Set that if the rest of the rule allows it, or choose another action",
      "automation_rules[\"c_case\"].tenant_wide: is for alert rules: a case rule covers every case of its case_types",
      "automation_rules[\"c_case\"].conditions: check more than one SLA policy, and Graph takes one in a rule: split the rule",
      "automation_rules[\"c_case\"].conditions[0].property: caseType is not for a check: in a case rule it comes from case_types. Leave this check out, with any group that is then empty. If the rule then has no conditions, set match_all to true, and it acts on every alert or case it covers",
      "automation_rules[\"c_case\"].conditions[1].property: caseIncidentLastModifiedBy is in Graph's list of properties, but Graph refuses it in every rule",
      "automation_rules[\"c_case\"].conditions[2].property: casePriority is for Default cases only. Set case_types to [Default] if the rest of the rule allows it, or give this check a rule of its own",
      "automation_rules[\"c_case\"].conditions[3].property: caseSlaPolicyDictionary belongs to one case type, so case_types must name just one",
      "automation_rules[\"c_case\"].conditions[3].operator: does not apply to caseSlaPolicyDictionary, which can only be checked for a change: leave it out, set triggers_when to updated, and change to changedFrom or changedTo",
      "automation_rules[\"c_case\"].conditions[4].property: caseSlaPolicyDictionary belongs to one case type, so case_types must name just one",
      "automation_rules[\"c_case\"].conditions[4].change: must be changedFrom or changedTo for caseSlaPolicyDictionary",
      "automation_rules[\"c_case\"].conditions[5].operator: must be left out with change",
      "automation_rules[\"c_case\"].action: must be exactly one of create_case_tasks, send_case_email, update_case, and has run_playbook, send_case_email",
      "automation_rules[\"c_case\"].action.run_playbook: takes an alert or an incident case. In a case rule, set case_types to [Incident] if the rest of the rule allows it, or choose another action",
      "automation_rules[\"d_change\"].case_types: must be Incident, Default or both, each once",
      "automation_rules[\"d_change\"].conditions[0].change: needs triggers_when set to updated",
      "automation_rules[\"d_change\"].action.create_case_tasks: must be 1 to 10 tasks",
      "automation_rules[\"e_alert_fields\"].action.update_alert.status: must be one of new, inProgress, resolved",
      "automation_rules[\"e_alert_fields\"].action.update_alert.determination: must be one of malware, unwantedSoftware, multiStagedAttack, compromisedAccount, phishing, maliciousUserActivity, other with classification truePositive",
      "automation_rules[\"f_case_fields\"].action.update_case.classification: is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something",
      "automation_rules[\"f_case_fields\"].action.update_case.priority: must be one of veryLow, low, medium, high, critical",
      "automation_rules[\"f_case_fields\"].action.update_case.severity: must be one of informational, low, medium, high",
      "automation_rules[\"f_case_fields\"].action.update_case.severity: is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something",
      "automation_rules[\"f_case_fields\"].action.update_case.determination: must be one of notMalicious, notEnoughDataToValidate, other with classification falsePositive",
      "automation_rules[\"f_case_fields\"].action.update_case.determination: is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something",
      "automation_rules[\"g_tasks\"].action.create_case_tasks[0].priority: must be one of low, medium, high",
      "automation_rules[\"g_tasks\"].action.create_case_tasks[0].status: must be one of new, inProgress, failed, partiallyCompleted, skipped, completed",
      "automation_rules[\"g_tasks\"].action.create_case_tasks[1].priority: must be one of low, medium, high",
      "automation_rules[\"g_tasks\"].action.create_case_tasks[1].status: must be one of new, inProgress, failed, partiallyCompleted, skipped, completed",
      "automation_rules[\"h_misspelt_conditions\"].conditions: must have at least one item. To act on every alert or case the rule covers, set match_all to true instead. Terraform drops a key it does not know, so a misspelt conditions would otherwise do that without a word",
      "automation_rules[\"i_all_and_some\"].match_all: is for a rule with no conditions: leave out one or the other",
      "automation_rules[\"j_fourth_level\"].conditions[0].any[0].all[0]: must be one check, with a property: this is the last of the three levels Graph takes, so there is no room for a group",
      "automation_rules[\"k_empty_case_type\"].case_types: must be Incident, Default or both, each once",
    ])
    error_message = "One plan should name every problem, by rule and field:\n${join("\n", flatten(values(local.violations)))}"
  }
}

# The run above also has problems in values, which a precondition of their own refuses. This one has none.
run "refuses_a_rule_for_its_configuration_alone" {
  command = plan

  variables {
    automation_rules = {
      misspelt = { triggers_on = "case", triggers_when = "update", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition     = length(local.violations["misspelt"]) == 1 && length(local.computed_violations["misspelt"]) == 0
    error_message = "The one problem should be in what the configuration settles, so that nothing else can fail this plan."
  }
}

# The same for what may be known only at apply: ids, times, text and values.
run "refuses_values_graph_would" {
  command = plan

  variables {
    automation_rules = {
      a_alert = {
        display_name         = " "
        id                   = "triage"
        expiration_date_time = "2099-06-30T18:00:00+01:00"
        triggers_on          = "alert"
        workspace_ids        = ["11111111-1111-1111-1111-111111111111", "22222222222222222222222222222222"]
        conditions = [
          { any = [{ property = "alertSeverity", values = ["High"] }], values = ["x"] },
          { property = "alertSeverity", values = ["Critical"], field_id = "33333333-3333-3333-3333-333333333333" },
          { property = "alertStatus" },
          { property = "alertCustomDetectionName", values = ["Beacon", " "] },
        ]
        action = { run_playbook = { playbook_id = "Triage" } }
      }
      b_scope = {
        triggers_on = "alert"
        match_all   = true
        action      = { update_alert = { status = "new", classification = "truePositive", determination = "malware", assigned_to = format("%0101d", 0) } }
      }
      c_scopes = {
        display_name  = format("%0201d", 0)
        triggers_on   = "alert"
        tenant_wide   = true
        workspace_ids = ["11111111-1111-1111-1111-111111111111"]
        match_all     = true
        action        = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      d_case = {
        triggers_on   = "case"
        triggers_when = "updated"
        workspace_ids = ["11111111-1111-1111-1111-111111111111"]
        case_types    = ["Default"]
        conditions = [
          { property = "caseStatus", values = ["Closed"] },
          { property = "caseDueDate", values = ["2027-06-30", "2027-07-30"] },
          { property = "caseDueDate", operator = "isBefore", values = ["2027-02-30"] },
          { property = "caseCustomField", operator = "isAfter", values = ["soon"], sla_policy_id = "55555555-5555-5555-5555-555555555555" },
          { property = "caseSlaPolicyDictionary", change = "changedTo", values = ["Late"], sla_policy_id = "silver" },
          { property = "caseAssignedTo", change = "changed", values = ["soc@example.com"] },
        ]
        action = {
          update_case = {
            assigned_to    = format("%0151d", 0)
            case_status_id = "Closed"
            closing_notes  = format("%05001d", 0)
            custom_fields = {
              "Region"                               = { text = "UK" }
              "33333333-3333-3333-3333-333333333333" = { text = format("%0501d", 0) }
              "44444444-4444-4444-4444-444444444444" = { options = ["One", " "] }
              "55555555-5555-5555-5555-555555555555" = { number = 1.5 }
              "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE" = { text = "UK" }
              "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee" = { date_time = "2099-06-30" }
              "66666666-6666-6666-6666-666666666666" = {}
              "77777777-7777-7777-7777-777777777777" = null
            }
            display_name                  = ""
            due_date_time                 = "2099-06-30T17:00:00.5Z"
            email_notification_recipients = [for i in range(31) : "soc@example.com"]
            summary                       = "Not on this case type."
            tags                          = [format("%051d", 0)]
          }
        }
      }
      e_nothing = {
        triggers_on = "case"
        case_types  = ["Incident", "Default"]
        match_all   = true
        action      = { update_case = { email_notification_recipients = ["soc@example.com"], tags = [] } }
      }
      f_field = {
        triggers_on = "case"
        case_types  = ["Incident", "Default"]
        match_all   = true
        action      = { update_case = { custom_fields = { "33333333-3333-3333-3333-333333333333" = { text = "UK" } } } }
      }
      g_email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = ["the soc"] } }
      }
      h_task = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { create_case_tasks = [{ priority = "high", due_date_time = "tomorrow" }] }
      }
      # One workspace, in capitals and not.
      i_one_workspace_twice = {
        triggers_on   = "alert"
        workspace_ids = ["AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"]
        match_all     = true
        action        = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      j_blank_tag = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { update_case = { email_notification_recipients = ["the soc"], tags = [" "] } }
      }
      k_custom_fields = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          update_case = {
            custom_fields = {
              "33333333333333333333333333333333"     = { text = "UK" }
              "44444444-4444-4444-4444-444444444444" = { number = 2147483648 }
            }
          }
        }
      }
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition     = length(flatten(values(local.violations))) == 0
    error_message = "None of these is for the first list:\n${join("\n", flatten(values(local.violations)))}"
  }

  assert {
    condition = join("\n", flatten(values(local.computed_violations))) == join("\n", [
      "automation_rules[\"a_alert\"].id: must be a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"a_alert\"].display_name: must not be blank or longer than 200 characters. It is the key when not given",
      "automation_rules[\"a_alert\"].expiration_date_time: must be a time in UTC written like 2027-06-30T17:00:00Z, with no offset or fraction",
      "automation_rules[\"a_alert\"].workspace_ids: must be workspace GUIDs with their hyphens, each once",
      "automation_rules[\"a_alert\"].conditions[0].values: is for a check, not a group",
      "automation_rules[\"a_alert\"].conditions[1].field_id: is for caseCustomField only",
      "automation_rules[\"a_alert\"].conditions[1].values: must be from Informational, Low, Medium, High",
      "automation_rules[\"a_alert\"].conditions[2].values: must have at least one value",
      "automation_rules[\"a_alert\"].conditions[3].values: must not hold a blank: write the value, or take it out if another is left",
      "automation_rules[\"a_alert\"].action.run_playbook.playbook_id: must be a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"b_scope\"].workspace_ids: must name at least one workspace. For every workspace, set tenant_wide to true instead",
      "automation_rules[\"b_scope\"].action.update_alert.assigned_to: must be at most 100 characters",
      "automation_rules[\"c_scopes\"].display_name: must not be blank or longer than 200 characters. It is the key when not given",
      "automation_rules[\"c_scopes\"].workspace_ids: cannot go with tenant_wide, which covers every workspace: leave out one or the other",
      "automation_rules[\"d_case\"].workspace_ids: is for alert rules: a case rule covers every case of its case_types",
      "automation_rules[\"d_case\"].conditions[3].field_id: must be a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"d_case\"].conditions[3].sla_policy_id: is for caseSlaPolicyDictionary only",
      "automation_rules[\"d_case\"].conditions[4].sla_policy_id: must be a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"d_case\"].conditions[0].values: must be the status's id, a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730, not its name",
      "automation_rules[\"d_case\"].conditions[1].values: must be one date or time, such as 2027-06-30 or 2027-06-30T17:00:00Z",
      "automation_rules[\"d_case\"].conditions[2].values: must be one date or time, such as 2027-06-30 or 2027-06-30T17:00:00Z",
      "automation_rules[\"d_case\"].conditions[3].values: must be one date or time, such as 2027-06-30 or 2027-06-30T17:00:00Z",
      "automation_rules[\"d_case\"].conditions[4].values: must be from Active, AtRisk, Breached, Paused, CompletedMet, CompletedBreached",
      "automation_rules[\"d_case\"].conditions[5].values: must be left out with change set to changed, which matches any change",
      "automation_rules[\"d_case\"].action.update_case.assigned_to: must be at most 150 characters",
      "automation_rules[\"d_case\"].action.update_case.closing_notes: must be at most 5000 characters",
      "automation_rules[\"d_case\"].action.update_case.display_name: must not be blank or longer than 150 characters",
      "automation_rules[\"d_case\"].action.update_case.summary: is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something",
      "automation_rules[\"d_case\"].action.update_case.due_date_time: must be a time in UTC written like 2027-06-30T17:00:00Z, with no offset or fraction",
      "automation_rules[\"d_case\"].action.update_case.email_notification_recipients: must be at most 30 email addresses",
      "automation_rules[\"d_case\"].action.update_case.case_status_id: must be the status's id, a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730, not its name",
      "automation_rules[\"d_case\"].action.update_case.tags: must be at most 30 tags, each of 1 to 50 characters",
      "automation_rules[\"d_case\"].action.update_case.tags: is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something",
      "automation_rules[\"d_case\"].action.update_case.custom_fields: name one field twice",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"66666666-6666-6666-6666-666666666666\"]: must have exactly one of text, options, number and date_time",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"77777777-7777-7777-7777-777777777777\"]: must have exactly one of text, options, number and date_time",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"Region\"]: must have the field's id as its key, a GUID with its hyphens, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"33333333-3333-3333-3333-333333333333\"].text: must be at most 500 characters",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"44444444-4444-4444-4444-444444444444\"].options: must have at least one value, each of 1 to 500 characters",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"55555555-5555-5555-5555-555555555555\"].number: must be a whole number from 0 to 2147483647",
      "automation_rules[\"d_case\"].action.update_case.custom_fields[\"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee\"].date_time: must be a time in UTC written like 2027-06-30T17:00:00Z, with no offset or fraction",
      "automation_rules[\"e_nothing\"].action.update_case: must set at least one field of the case: telling email_notification_recipients changes nothing by itself",
      "automation_rules[\"f_field\"].action.update_case.custom_fields: belong to one case type: name just one in case_types, or leave them out if the action still sets something",
      "automation_rules[\"g_email\"].action.send_case_email.recipients: must be 1 to 50 email addresses",
      "automation_rules[\"h_task\"].action.create_case_tasks[0].display_name: must not be blank or longer than 150 characters",
      "automation_rules[\"h_task\"].action.create_case_tasks[0].due_date_time: must be a time in UTC written like 2027-06-30T17:00:00Z, with no offset or fraction",
      "automation_rules[\"i_one_workspace_twice\"].workspace_ids: must be workspace GUIDs with their hyphens, each once",
      "automation_rules[\"j_blank_tag\"].action.update_case.email_notification_recipients: must be at most 30 email addresses",
      "automation_rules[\"j_blank_tag\"].action.update_case.tags: must be at most 30 tags, each of 1 to 50 characters",
      "automation_rules[\"k_custom_fields\"].action.update_case.custom_fields[\"33333333333333333333333333333333\"]: must have the field's id as its key, a GUID with its hyphens, such as 6db665e6-8294-47ee-ab0e-2036403cd730",
      "automation_rules[\"k_custom_fields\"].action.update_case.custom_fields[\"44444444-4444-4444-4444-444444444444\"].number: must be a whole number from 0 to 2147483647",
    ])
    error_message = "One plan should name every value Graph would refuse, by rule and field:\n${join("\n", flatten(values(local.computed_violations)))}"
  }
}

# An item left empty in a YAML list is null. It should be refused by name wherever it is, and not stop
# Terraform on a function that cannot take it.
run "refuses_an_empty_item_in_a_list" {
  command = plan

  variables {
    automation_rules = {
      a_alert = {
        triggers_on   = "alert"
        workspace_ids = [null]
        conditions    = [{ property = "alertProductName", values = [null] }]
        action        = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
      b_email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = [null] } }
      }
      c_case = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          update_case = {
            custom_fields                 = { "33333333-3333-3333-3333-333333333333" = { options = [null] } }
            email_notification_recipients = [null]
            tags                          = [null]
          }
        }
      }
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition = join("\n", concat(flatten(values(local.violations)), flatten(values(local.computed_violations)))) == join("\n", [
      "automation_rules[\"a_alert\"].workspace_ids: must be workspace GUIDs with their hyphens, each once",
      "automation_rules[\"a_alert\"].conditions[0].values: must not hold a blank: write the value, or take it out if another is left",
      "automation_rules[\"b_email\"].action.send_case_email.recipients: must be 1 to 50 email addresses",
      "automation_rules[\"c_case\"].action.update_case.email_notification_recipients: must be at most 30 email addresses",
      "automation_rules[\"c_case\"].action.update_case.tags: must be at most 30 tags, each of 1 to 50 characters",
      "automation_rules[\"c_case\"].action.update_case.custom_fields[\"33333333-3333-3333-3333-333333333333\"].options: must have at least one value, each of 1 to 500 characters",
    ])
    error_message = "An empty item should be refused by rule and field:\n${join("\n", concat(flatten(values(local.violations)), flatten(values(local.computed_violations))))}"
  }
}

# The plan is where a change is read before it is made, so it has to show everything but the value that
# the caller marks. jsonencode() is sensitive when anything inside is.
run "a_sensitive_value_hides_nothing_else" {
  command = plan

  variables {
    automation_rules = {
      email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        conditions = [
          {
            any = [
              { property = "caseIncidentTags", operator = "isAnyOf", values = ["open", sensitive("payroll")] },
              { property = "caseIncidentSeverity", values = ["High"] },
            ]
          },
          { property = "caseIncidentSeverity", operator = "isNot", values = ["Low"] },
        ]
        action = { send_case_email = { recipients = ["soc@example.com", sensitive("ada@example.com")] } }
      }
      other_email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = ["soc@example.com"] } }
      }
      whole_action = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = sensitive({ send_case_email = { recipients = ["ada@example.com"] } })
      }
      nested = {
        triggers_on = "alert"
        tenant_wide = true
        conditions  = [{ any = [{ all = [{ property = "alertTitle", operator = "contains", values = [sensitive("payroll")] }, { property = "alertSeverity", values = ["High"] }] }, { property = "alertStatus", values = ["New"] }] }]
        action      = { update_alert = { status = "inProgress", classification = "truePositive", determination = "malware", assigned_to = sensitive("ada@example.com") } }
      }
      playbook = {
        triggers_on = "alert"
        tenant_wide = true
        match_all   = true
        action      = { run_playbook = { playbook_id = sensitive("22222222-2222-2222-2222-222222222222") } }
      }
      tasks = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { create_case_tasks = [{ display_name = "Look" }, { display_name = "Call", assigned_to = sensitive("ada@example.com") }] }
      }
      update = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          update_case = {
            severity = "high"
            tags     = ["open", sensitive("payroll")]
            custom_fields = {
              "33333333-3333-3333-3333-333333333333" = { text = sensitive("payroll") }
              "44444444-4444-4444-4444-444444444444" = { number = 4 }
            }
          }
        }
      }
    }
  }

  assert {
    condition = { for key, body in local.bodies : key => [for field, value in body.action.actionRequestPayload : field if issensitive(jsonencode(value))] } == {
      email        = ["recipients"]
      nested       = ["assignedTo"]
      other_email  = []
      playbook     = ["playbookId"]
      tasks        = ["tasks"]
      update       = ["customFields", "tags"]
      whole_action = ["recipients"]
    }
    error_message = "A sensitive value in an action should hide its own field, and nothing in another rule."
  }

  assert {
    condition     = !anytrue([for body in values(local.bodies) : issensitive(body) || issensitive(body.action) || issensitive(body.action.actionType) || issensitive(body.action.actionRequestPayload) || issensitive(body.conditions)])
    error_message = "What a rule does, and to what, should be in the plan whatever value is sensitive."
  }

  # A part of something that is hidden as a whole does not look hidden by itself: what is found about it
  # is sensitive instead. So each of these two fails on that as well.
  assert {
    condition = anytrue([for found in [jsonencode({
      fields     = [for field in local.bodies["update"].action.actionRequestPayload.customFields : [for name, value in field : name if issensitive(value)]]
      recipients = [for who in local.bodies["email"].action.actionRequestPayload.recipients : issensitive(who)]
      tags       = [for tag in local.bodies["update"].action.actionRequestPayload.tags : issensitive(tag)]
      tasks      = [for task in local.bodies["tasks"].action.actionRequestPayload.tasks : [for name, value in task : name if issensitive(value)]]
    })] : found == jsonencode({ fields = [["value"], []], recipients = [false, true], tags = [false, true], tasks = [[], ["assignedTo"]] }) if !issensitive(found)])
    error_message = "In a list, only the sensitive item should be hidden, and in an item only the sensitive field."
  }

  assert {
    condition = anytrue([for found in [jsonencode({
      items  = [for item in local.bodies["email"].conditions.innerConditions : issensitive(jsonencode(item))]
      group  = [for check in local.bodies["email"].conditions.innerConditions[1].innerConditions : [for name, value in check : name if issensitive(jsonencode(value))]]
      values = [for value in local.bodies["email"].conditions.innerConditions[1].innerConditions[0].propertyValues : issensitive(value)]
      nested = [for item in local.bodies["nested"].conditions.innerConditions : issensitive(jsonencode(item))]
      inner  = [for check in local.bodies["nested"].conditions.innerConditions[0].innerConditions : [for name, value in check : name if issensitive(jsonencode(value))]]
    })] : found == jsonencode({ items = [false, true, false], group = [["propertyValues"], []], values = [false, true], nested = [true, false], inner = [["propertyValues"], []] }) if !issensitive(found)])
    error_message = "In a rule's conditions, only the sensitive value should be hidden."
  }
}

run "plans_rules_that_are_sensitive_as_a_whole" {
  command = plan

  module {
    source = "./tests/sensitive-rules"
  }

  assert {
    condition     = output.ids == { tasks = "8cc27eea-8f1c-5ed7-bf51-a5ad3b2db3ed" }
    error_message = "A map from a sensitive variable should make the same rules."
  }
}

# Terraform hides a message with anything sensitive in it, so no list of problems or warnings may be.
run "names_a_problem_in_a_sensitive_value" {
  command = plan

  variables {
    automation_rules = {
      email = {
        triggers_on          = "case"
        case_types           = ["Incident"]
        expiration_date_time = sensitive("2020-01-01T00:00:00Z")
        match_all            = true
        action               = { send_case_email = { recipients = ["soc@example.com", sensitive("the soc")] } }
      }
      product = {
        triggers_on = "case"
        case_types  = ["Incident"]
        conditions  = sensitive([{ property = "caseAlertProductName", operator = "isAnyOf", values = ["Contoso"] }])
        action      = { create_case_tasks = [{ display_name = "Look" }] }
      }
    }
  }

  expect_failures = [terraform_data.id, check.expiry_is_ahead, check.products_are_known]

  assert {
    condition     = !anytrue([for list in concat(values(local.violations), values(local.computed_violations), [local.expired, local.unknown_products]) : issensitive(list)])
    error_message = "A sensitive address, time or list of conditions should leave the problems and the warnings readable."
  }

  assert {
    condition     = local.computed_violations["email"] == ["automation_rules[\"email\"].action.send_case_email.recipients: must be 1 to 50 email addresses"] && local.expired == ["email"] && local.unknown_products == ["automation_rules[\"product\"].conditions[0].values[0]"]
    error_message = "The problem and the warnings should name the rule and the field, and not the value."
  }
}

run "takes_the_most_graph_does" {
  command = plan

  variables {
    automation_rules = {
      nodes = {
        display_name = format("%0200d", 0)
        triggers_on  = "case"
        case_types   = ["Incident"]
        # With the case type and the group around them all, 50 nodes.
        conditions = concat(
          [{ any = [for i in range(23) : { property = "caseDisplayName", operator = "contains", values = ["${i}"] }] }],
          [for i in range(24) : { property = "caseDescription", operator = "contains", values = ["${i}"] }],
        )
        action = { create_case_tasks = [for i in range(10) : { display_name = format("%0150d", 0), description = "", assigned_to = "" }] }
      }
      update = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action = {
          update_case = {
            assigned_to = format("%0150d", 0)
            custom_fields = {
              "33333333-3333-3333-3333-333333333333" = { number = 2147483647 }
              "44444444-4444-4444-4444-444444444444" = { text = format("%0500d", 0) }
              "55555555-5555-5555-5555-555555555555" = { options = [format("%0500d", 0)] }
            }
            description                   = format("%05000d", 0)
            email_notification_recipients = [for i in range(30) : "soc@example.com"]
            tags                          = [for i in range(30) : format("%050d", 0)]
          }
        }
      }
      email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = [for i in range(50) : "soc@example.com"] } }
      }
      # An alert rule has no case type, and one condition needs no group around it.
      alert = {
        triggers_on = "alert"
        tenant_wide = true
        conditions  = [{ any = [for i in range(49) : { property = "alertTitle", operator = "contains", values = ["${i}"] }] }]
        action      = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
    }
  }

  assert {
    condition     = local.node_counts["nodes"] == 50 && local.node_counts["alert"] == 50 && length(msgraph_update_resource.this) == 4
    error_message = "A rule at every limit should be taken."
  }
}

run "refuses_more_than_graph_takes" {
  command = plan

  variables {
    automation_rules = {
      nodes = {
        triggers_on = "case"
        case_types  = ["Incident"]
        conditions = concat(
          [{ any = [for i in range(23) : { property = "caseDisplayName", operator = "contains", values = ["${i}"] }] }],
          [for i in range(25) : { property = "caseDescription", operator = "contains", values = ["${i}"] }],
        )
        action = { create_case_tasks = [for i in range(11) : { display_name = "Look" }] }
      }
      email = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { send_case_email = { recipients = [for i in range(51) : "soc@example.com"] } }
      }
      update = {
        triggers_on = "case"
        case_types  = ["Incident"]
        match_all   = true
        action      = { update_case = { tags = [for i in range(31) : "x"] } }
      }
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition = join("\n", concat(flatten(values(local.violations)), flatten(values(local.computed_violations)))) == join("\n", [
      "automation_rules[\"nodes\"].conditions: make 51 nodes, and Graph takes 50, counting each check, each group, the case type and the group around them all: split the rule",
      "automation_rules[\"nodes\"].action.create_case_tasks: must be 1 to 10 tasks",
      "automation_rules[\"email\"].action.send_case_email.recipients: must be 1 to 50 email addresses",
      "automation_rules[\"update\"].action.update_case.tags: must be at most 30 tags, each of 1 to 50 characters",
    ])
    error_message = "One more than each limit should be refused:\n${join("\n", concat(flatten(values(local.violations)), flatten(values(local.computed_violations))))}"
  }
}

run "refuses_two_rules_with_one_id" {
  command = plan

  variables {
    automation_rules = {
      one = { triggers_on = "case", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
      two = { id = "ECDAE6DDE69A517185F18E5A2A32083D", triggers_on = "case", case_types = ["Default"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition     = length(flatten([values(local.violations), values(local.computed_violations)])) == 0
    error_message = "Nothing else should be wrong with these two, so that only the id they share can fail this plan."
  }
}

run "refuses_an_empty_entry" {
  command = plan

  variables {
    automation_rules = {
      nothing = null
      # What is said of the first must not be hidden by the second.
      email = { triggers_on = "case", case_types = ["Incident"], match_all = true, action = { send_case_email = { recipients = [sensitive("soc@example.com")] } } }
    }
  }

  expect_failures = [var.automation_rules]
}

run "refuses_a_rule_with_no_trigger" {
  command = plan

  variables {
    automation_rules = {
      triage = { triggers_on = null, match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  expect_failures = [var.automation_rules]
}

run "refuses_a_rule_with_no_action" {
  command = plan

  variables {
    automation_rules = {
      triage = { triggers_on = "case", case_types = ["Incident"], match_all = true, action = null }
    }
  }

  expect_failures = [var.automation_rules]
}

run "refuses_an_unknown_api_version" {
  command = plan

  variables {
    api_version = "v2.0"
  }

  expect_failures = [var.api_version]
}

# Each of the first five matches what the provider tests for an answer that worked, and the provider takes
# null as a match for anything, so every call would be sent again until its timeout.
run "refuses_a_retry_on_unavailable" {
  command = plan

  variables {
    retry_error_message_regex = ["temporarily unavailable", "(?i)unavailable"]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "refuses_a_retry_on_error" {
  command = plan

  variables {
    retry_error_message_regex = ["(?i)error"]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "refuses_a_retry_on_the_address" {
  command = plan

  variables {
    retry_error_message_regex = ["(?i)automation"]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "refuses_a_retry_on_the_start_of_an_answer" {
  command = plan

  variables {
    retry_error_message_regex = ["^PATCH"]
  }

  expect_failures = [var.retry_error_message_regex]
}

# The provider looks at the body too, and an error often names a property.
run "refuses_a_retry_on_the_name_of_a_property" {
  command = plan

  variables {
    retry_error_message_regex = ["(?i)trigger"]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "refuses_a_retry_on_null" {
  command = plan

  variables {
    retry_error_message_regex = ["temporarily unavailable", null]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "refuses_a_retry_that_is_not_an_expression" {
  command = plan

  variables {
    retry_error_message_regex = ["temporarily unavailable("]
  }

  expect_failures = [var.retry_error_message_regex]
}

# The provider refuses an empty list, with an error that does not name the input.
run "no_retry_expressions_means_none" {
  command = plan

  variables {
    retry_error_message_regex = []
    automation_rules = {
      tasks = { triggers_on = "case", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  assert {
    condition     = msgraph_update_resource.this["tasks"].retry == null && msgraph_resource_action.delete["tasks"].retry == null
    error_message = "An empty list should count as one that was not given."
  }
}

# A 404 is how Graph says that a rule is gone. A plan gets one for each rule that was deleted in the portal.
run "refuses_a_retry_on_a_404" {
  command = plan

  variables {
    retry_error_message_regex = ["(?i)not found"]
  }

  expect_failures = [var.retry_error_message_regex]
}

# One run can only show that a whole list is refused, so the words are looked for here. ^ has to match at the
# start of each answer, and not of the first alone.
run "knows_the_answers_not_to_retry" {
  command = plan

  assert {
    condition = alltrue([
      for expression in [
        "^GET https://graph.microsoft.com/beta/security/automation/rules/", "^PATCH https", "^DELETE https",
        "^RESPONSE 200: 200 OK", "^RESPONSE 201: 201 Created", "^RESPONSE 204: 204 No Content", "^ERROR CODE UNAVAILABLE", "no body$",
        "@odata.type", "displayName", "(?i)expiration", "createdBy", "caseType", "caseIncidentSeverity", "caseEvidenceUrlUrl",
        "^RESPONSE 404: 404 Not Found", "^ERROR CODE: notFound", "\"code\": \"notFound\"", "resource was not found", "message", "innerError", "request-id",
      ] : can(regex("(?m)${expression}", local.answers_not_to_retry))
    ])
    error_message = "Each of these is in an answer that worked, or in the 404 for a rule that is gone."
  }
}

run "warns_of_a_passed_expiry" {
  command = plan

  variables {
    automation_rules = {
      old = { expiration_date_time = "2020-01-01T00:00:00Z", triggers_on = "case", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
      new = { expiration_date_time = "2099-01-01T00:00:00Z", triggers_on = "case", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  # A warning only: a rule that lapses must not hold up every other change.
  expect_failures = [check.expiry_is_ahead]

  assert {
    condition     = local.expired == ["old"] && length(flatten([values(local.violations), values(local.computed_violations)])) == 0
    error_message = "Only the rule whose expiry has passed should be named, and nothing should be refused."
  }
}

run "warns_of_two_rules_with_one_name" {
  command = plan

  variables {
    automation_rules = {
      one = { display_name = "Triage", triggers_on = "case", case_types = ["Incident"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
      two = { display_name = "triage ", triggers_on = "case", case_types = ["Default"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
      ten = { triggers_on = "case", case_types = ["Default"], match_all = true, action = { create_case_tasks = [{ display_name = "Look" }] } }
    }
  }

  expect_failures = [check.names_are_unique]

  assert {
    condition     = local.same_names == ["one, two"]
    error_message = "The rules that share a name should be named, and no other."
  }
}

run "warns_of_an_unknown_product" {
  command = plan

  variables {
    automation_rules = {
      triage = {
        triggers_on = "alert"
        tenant_wide = true
        conditions  = [{ any = [{ property = "alertProductName", values = ["Microsoft Sentinel", "Microsoft 365 Defender"] }, { property = "alertTitle", operator = "contains", values = ["Contoso"] }] }]
        action      = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } }
      }
    }
  }

  # A warning only: the names known to work may not be all that Graph takes.
  expect_failures = [check.products_are_known]

  assert {
    condition     = local.unknown_products == ["automation_rules[\"triage\"].conditions[0].any[0].values[1]"] && msgraph_update_resource.this["triage"].body.conditions.innerConditions[0].propertyValues[1] == "Microsoft 365 Defender"
    error_message = "The warning should say where the product is, and the product should be sent as it was given."
  }
}

# Ids, text and values that another resource makes in the same run. The plan must still know which
# rules there will be, and everything about them that does not come from there: Terraform fails an
# assertion that rests on an unknown value.
run "plans_with_unknown_values" {
  command = plan

  module {
    source = "./tests/unknown-values"
  }

  assert {
    condition     = keys(output.automation_rules) == ["alert", "case", "email"] && [for rule in values(output.automation_rules) : rule.display_name] == ["alert", "case", "email"]
    error_message = "A plan should list every rule by name while its ids and values are still unknown."
  }

  assert {
    condition     = [for key in ["alert", "email"] : output.automation_rules[key].url] == ["security/automation/rules/${output.automation_rules["alert"].id}", "security/automation/rules/c1d4285a-aa7b-5f78-9d9a-dee46cd2d121"]
    error_message = "A value that is not known yet should hide neither its own rule's address nor another's."
  }
}

run "applies_what_was_unknown" {
  module {
    source = "./tests/unknown-values"
  }

  assert {
    condition     = output.automation_rules["case"].id == "6db665e6-8294-47ee-ab0e-2036403cd730" && output.automation_rules["case"].url == "security/automation/rules/6db665e6-8294-47ee-ab0e-2036403cd730"
    error_message = "An id made in the same run should be the rule's."
  }
}
