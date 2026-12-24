policytest {
  targets = ["msgraph_xdr_automation_rules.policy.hcl"]
}

locals {
  one_detection = {
    "@odata.type"  = "#microsoft.graph.security.automation.propertyCondition"
    property       = "alertCustomDetectionName"
    operator       = "is"
    propertyValues = ["Authorised test beacon"]
  }
}

# A rule that sorts alerts and leaves them open needs no conditions and no end.
resource "msgraph_update_resource" "assigns_alerts" {
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000001"
    body = {
      displayName = "example"
      trigger     = { isEnabled = true, expirationDateTime = null, triggersOn = "alert", triggersWhen = "created" }
      conditions  = null
      action = {
        actionProviderType   = "microsoft"
        actionType           = "updateAlert"
        actionRequestPayload = { status = "inProgress", classification = null, determination = null, assignedTo = "analyst@example.com" }
      }
    }
  }
}

resource "msgraph_update_resource" "resolves_one_detection_until_a_date" {
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000002"
    body = {
      trigger    = { isEnabled = true, expirationDateTime = "2027-06-30T17:00:00Z", triggersOn = "alert", triggersWhen = "created" }
      conditions = local.one_detection
      action     = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

resource "msgraph_update_resource" "resolves_every_alert" {
  expect_failure = true
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000003"
    body = {
      trigger    = { isEnabled = true, expirationDateTime = "2027-06-30T17:00:00Z", triggersOn = "alert", triggersWhen = "created" }
      conditions = null
      action     = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

resource "msgraph_update_resource" "resolves_for_ever" {
  expect_failure = true
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000004"
    body = {
      trigger    = { isEnabled = true, expirationDateTime = null, triggersOn = "alert", triggersWhen = "created" }
      conditions = local.one_detection
      action     = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

# The address in capitals, with a slash, and nothing said about the conditions or whether the rule is on.
resource "msgraph_update_resource" "resolves_and_leaves_out_the_conditions" {
  expect_failure = true
  attrs = {
    url = "/Security/Automation/Rules/00000000-0000-0000-0000-000000000005"
    body = {
      trigger = { expirationDateTime = "2027-06-30T17:00:00Z", triggersOn = "alert", triggersWhen = "created" }
      action  = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

# The same with nothing said about when it ends.
resource "msgraph_update_resource" "resolves_and_leaves_out_the_end" {
  expect_failure = true
  attrs = {
    url = "/Security/Automation/Rules/00000000-0000-0000-0000-000000000006"
    body = {
      trigger    = { triggersOn = "alert", triggersWhen = "created" }
      conditions = local.one_detection
      action     = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

resource "msgraph_update_resource" "switched_off" {
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000007"
    body = {
      trigger    = { isEnabled = false, expirationDateTime = null, triggersOn = "alert", triggersWhen = "created" }
      conditions = null
      action     = { actionType = "updateAlert", actionRequestPayload = { status = "resolved" } }
    }
  }
}

# A playbook has no status to set.
resource "msgraph_update_resource" "runs_a_playbook" {
  attrs = {
    url = "security/automation/rules/00000000-0000-0000-0000-000000000008"
    body = {
      trigger    = { isEnabled = true, expirationDateTime = null, triggersOn = "alert", triggersWhen = "created" }
      conditions = null
      action     = { actionType = "runPlaybook", actionRequestPayload = { playbookId = "00000000-0000-0000-0000-000000000009" } }
    }
  }
}

# Something else in Graph is not an automation rule.
resource "msgraph_update_resource" "something_else" {
  attrs = {
    url = "security/example/00000000-0000-0000-0000-000000000010"
    body = {
      trigger = { isEnabled = true }
      action  = { actionRequestPayload = { status = "resolved" } }
    }
  }
}
