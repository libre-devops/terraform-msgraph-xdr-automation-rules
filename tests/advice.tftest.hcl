# Doing what a plan says must not lead to a refusal by the next one. Each case has a rule with a mistake that
# rests on another part of the rule, what the plan says about it, and the rule after doing just that, once for
# each way on that the plan offers. A change of words belongs here together with what the words then ask for.

mock_provider "msgraph" {}

variables {
  look = { create_case_tasks = [{ display_name = "Look" }] }

  incident = { triggers_on = "case", case_types = ["Incident"], match_all = true, action = var.look }
  updated  = { triggers_on = "case", triggers_when = "updated", case_types = ["Incident"], action = var.look }
  alert    = { triggers_on = "alert", tenant_wide = true, match_all = true, action = { run_playbook = { playbook_id = "22222222-2222-2222-2222-222222222222" } } }

  high_severity = { property = "caseIncidentSeverity", values = ["High"] }
  high_priority = { property = "casePriority", values = ["high"] }
  of_a_policy   = { property = "caseSlaPolicyDictionary", sla_policy_id = "55555555-5555-5555-5555-555555555555" }
  region        = { "33333333-3333-3333-3333-333333333333" = { text = "UK" } }

  incident_only = "is for Incident cases only. Set case_types to [Incident] if the rest of the rule allows it, or leave it out if the action still sets something"
  default_only  = "is for Default cases only. Set case_types to [Default] if the rest of the rule allows it, or leave it out if the action still sets something"
  no_case_type  = "caseType is not for a check: in a case rule it comes from case_types. Leave this check out, with any group that is then empty. If the rule then has no conditions, set match_all to true, and it acts on every alert or case it covers"
  goes_with     = "needs a classification that it goes with: falsePositive (notMalicious, notEnoughDataToValidate, other), informationalExpectedActivity (securityTesting, confirmedActivity, lineOfBusinessApplication, other), truePositive (apt, malware, securityPersonnel, unwantedSoftware, multiStagedAttack, compromisedAccount, phishing, maliciousUserActivity, other), unknown (unknown). Or leave it out if the action still sets something"

  cases = {
    # What triggers the rule, and what a rule of the other kind needs besides.
    trigger_misspelt = {
      wrong = { triggers_on = "incident", match_all = true, action = var.look }
      says  = ["triggers_on: must be alert or case. An alert rule also needs workspace_ids or tenant_wide, and a case rule case_types"]
      right = [var.incident, var.alert]
    }
    case_check_in_an_alert_rule = {
      wrong = { triggers_on = "alert", tenant_wide = true, conditions = [var.high_severity], action = var.alert.action }
      says  = ["conditions[0].property: caseIncidentSeverity is for rules with triggers_on set to case. Set that if the rest of the rule allows it, or give this check a rule of its own"]
      right = [var.alert, { triggers_on = "case", case_types = ["Incident"], conditions = [var.high_severity], action = var.alert.action }]
    }
    case_action_in_an_alert_rule = {
      wrong = merge(var.alert, { action = var.look })
      says  = ["action.create_case_tasks: is for rules with triggers_on set to case. Set that if the rest of the rule allows it, or choose another action"]
      right = [var.alert, var.incident]
    }

    # The case type. It can be all that a rule checks, or all that a group does.
    case_type_alone = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [{ property = "caseType", values = ["Incident"] }], action = var.look }
      says  = ["conditions[0].property: ${var.no_case_type}"]
      right = [var.incident]
    }
    case_type_in_a_group = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [{ any = [{ property = "caseType", values = ["Incident"] }] }, var.high_severity], action = var.look }
      says  = ["conditions[0].any[0].property: ${var.no_case_type}"]
      right = [{ triggers_on = "case", case_types = ["Incident"], conditions = [var.high_severity], action = var.look }]
    }
    case_type_on_an_alert = {
      wrong = { triggers_on = "alert", tenant_wide = true, conditions = [{ property = "caseType", values = ["Incident"] }], action = var.alert.action }
      says  = ["conditions[0].property: ${var.no_case_type}"]
      right = [var.alert]
    }

    # What is for one case type, where something else in the rule may be for the other.
    checks_of_both_types = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [var.high_severity, var.high_priority], action = var.look }
      says  = ["conditions[1].property: casePriority is for Default cases only. Set case_types to [Default] if the rest of the rule allows it, or give this check a rule of its own"]
      right = [
        { triggers_on = "case", case_types = ["Incident"], conditions = [var.high_severity], action = var.look },
        { triggers_on = "case", case_types = ["Default"], conditions = [var.high_priority], action = var.look },
      ]
    }
    playbook_for_a_default_case = {
      wrong = { triggers_on = "case", case_types = ["Default"], conditions = [var.high_priority], action = var.alert.action }
      says  = ["action.run_playbook: takes an alert or an incident case. In a case rule, set case_types to [Incident] if the rest of the rule allows it, or choose another action"]
      right = [{ triggers_on = "case", case_types = ["Default"], conditions = [var.high_priority], action = var.look }]
    }
    playbook_for_every_default_case = {
      wrong = merge(var.incident, { case_types = ["Default"], action = var.alert.action })
      says  = ["action.run_playbook: takes an alert or an incident case. In a case rule, set case_types to [Incident] if the rest of the rule allows it, or choose another action"]
      right = [merge(var.incident, { action = var.alert.action }), merge(var.incident, { case_types = ["Default"] })]
    }
    fields_of_both_types = {
      wrong = merge(var.incident, { action = { update_case = { priority = "high", severity = "high" } } })
      says  = ["action.update_case.priority: ${var.default_only}"]
      right = [merge(var.incident, { action = { update_case = { severity = "high" } } })]
    }

    # What is for one case type, and all that the action sets.
    severity_of_a_default_case = {
      wrong = merge(var.incident, { case_types = ["Default"], action = { update_case = { severity = "high" } } })
      says  = ["action.update_case.severity: ${var.incident_only}"]
      right = [merge(var.incident, { action = { update_case = { severity = "high" } } })]
    }
    summary_of_a_default_case = {
      wrong = merge(var.incident, { case_types = ["Default"], action = { update_case = { summary = "Seen" } } })
      says  = ["action.update_case.summary: ${var.incident_only}"]
      right = [merge(var.incident, { action = { update_case = { summary = "Seen" } } })]
    }
    tags_on_both_types = {
      wrong = merge(var.incident, { case_types = ["Incident", "Default"], action = { update_case = { description = "Seen", tags = ["seen"] } } })
      says  = ["action.update_case.tags: ${var.incident_only}"]
      right = [
        merge(var.incident, { action = { update_case = { description = "Seen", tags = ["seen"] } } }),
        merge(var.incident, { case_types = ["Incident", "Default"], action = { update_case = { description = "Seen" } } }),
      ]
    }
    custom_field_on_both_types = {
      wrong = merge(var.incident, { case_types = ["Incident", "Default"], action = { update_case = { custom_fields = var.region } } })
      says  = ["action.update_case.custom_fields: belong to one case type: name just one in case_types, or leave them out if the action still sets something"]
      right = [
        merge(var.incident, { action = { update_case = { custom_fields = var.region } } }),
        merge(var.incident, { case_types = ["Default"], action = { update_case = { custom_fields = var.region } } }),
      ]
    }

    # A determination and its classification.
    determination_alone = {
      wrong = merge(var.incident, { action = { update_case = { determination = "malware" } } })
      says  = ["action.update_case.determination: ${var.goes_with}"]
      right = [merge(var.incident, { action = { update_case = { classification = "truePositive", determination = "malware" } } })]
    }
    determination_beside_another_field = {
      wrong = merge(var.incident, { action = { update_case = { determination = "malware", summary = "Seen" } } })
      says  = ["action.update_case.determination: ${var.goes_with}"]
      right = [
        merge(var.incident, { action = { update_case = { classification = "truePositive", determination = "malware", summary = "Seen" } } }),
        merge(var.incident, { action = { update_case = { summary = "Seen" } } }),
      ]
    }
    alert_without_a_determination = {
      wrong = merge(var.alert, { action = { update_alert = { status = "resolved" } } })
      says = [
        "action.update_alert.classification: must be one of falsePositive, informationalExpectedActivity, truePositive",
        "action.update_alert.determination: needs a classification that it goes with: falsePositive (notMalicious, notEnoughDataToValidate, other), informationalExpectedActivity (securityTesting, confirmedActivity, lineOfBusinessApplication, other), truePositive (malware, unwantedSoftware, multiStagedAttack, compromisedAccount, phishing, maliciousUserActivity, other)",
      ]
      right = [merge(var.alert, { action = { update_alert = { status = "resolved", classification = "truePositive", determination = "phishing" } } })]
    }

    # A check of a change, which goes with triggers_when, operator and values.
    change_with_no_trigger_for_it = {
      wrong = merge(var.updated, { triggers_when = "update", conditions = [{ property = "caseStatus", change = "changed" }] })
      says  = ["triggers_when: must be created or updated", "conditions[0].change: needs triggers_when set to updated"]
      right = [merge(var.updated, { conditions = [{ property = "caseStatus", change = "changed" }] })]
    }
    trigger_of_an_alert_rule = {
      wrong = merge(var.alert, { triggers_when = "create" })
      says  = ["triggers_when: must be created for an alert rule: only a case can trigger a rule when it is updated"]
      right = [merge(var.alert, { triggers_when = "created" })]
    }
    # Graph reports no change of these, so each has to become a plain comparison.
    no_such_change = {
      wrong = merge(var.updated, { conditions = [
        { property = "caseAlertTitle", operator = "isAnyOf", change = "changedTo", values = ["ransom"] },
        { property = "caseAlertTitle", change = "changed", values = ["ransom"] },
        { property = "caseDueDate", change = "changed" },
      ] })
      says = [
        "conditions[0].change: must be left out: Graph does not report a change of caseAlertTitle",
        "conditions[1].change: must be left out: Graph does not report a change of caseAlertTitle",
        "conditions[1].operator: must be one of isAnyOf, isNoneOf for caseAlertTitle, not is",
        "conditions[2].change: must be left out: Graph does not report a change of caseDueDate",
        "conditions[2].values: must have at least one value",
      ]
      right = [merge(var.updated, { conditions = [
        { property = "caseAlertTitle", operator = "isAnyOf", values = ["ransom"] },
        { property = "caseAlertTitle", operator = "isNoneOf", values = ["ransom"] },
        { property = "caseDueDate", values = ["2027-06-30"] },
      ] })]
    }
    # It reports only a new tag, whatever the tag, and any of three changes of a status.
    other_change_of_the_tags = {
      wrong = merge(var.updated, { conditions = [{ property = "caseIncidentTags", change = "changedTo", values = ["payroll"] }, { property = "caseIncidentTags", change = "changed" }] })
      says = [
        "conditions[0].change: must be added for caseIncidentTags",
        "conditions[1].change: must be added for caseIncidentTags",
        "conditions[0].values: must be left out with change set to added, which matches any change",
      ]
      right = [merge(var.updated, { conditions = [{ property = "caseIncidentTags", change = "added" }, { property = "caseIncidentTags", change = "added" }] })]
    }
    other_change_of_a_status = {
      wrong = merge(var.updated, { conditions = [{ property = "caseStatus", change = "added" }, { property = "caseStatus", change = "added", values = ["88888888-8888-8888-8888-888888888888"] }] })
      says = [
        "conditions[0].change: must be changed or changedFrom or changedTo for caseStatus. changed takes no values, and the others need some",
        "conditions[1].change: must be changed or changedFrom or changedTo for caseStatus. changed takes no values, and the others need some",
      ]
      right = [
        merge(var.updated, { conditions = [{ property = "caseStatus", change = "changed" }] }),
        merge(var.updated, { conditions = [{ property = "caseStatus", change = "changedFrom", values = ["88888888-8888-8888-8888-888888888888"] }] }),
        merge(var.updated, { conditions = [{ property = "caseStatus", change = "changedTo", values = ["88888888-8888-8888-8888-888888888888"] }] }),
      ]
    }
    other_change_of_a_policy = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [merge(var.of_a_policy, { change = "changed" })], action = var.look }
      says = [
        "conditions[0].change: must be changedFrom or changedTo for caseSlaPolicyDictionary",
        "conditions[0].change: needs triggers_when set to updated",
        "conditions[0].values: must have at least one value",
      ]
      right = [for change in ["changedFrom", "changedTo"] : merge(var.updated, { conditions = [merge(var.of_a_policy, { change = change, values = ["Breached"] })] })]
    }
    policy_with_an_operator = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [merge(var.of_a_policy, { operator = "isNot", values = ["Breached"] })], action = var.look }
      says  = ["conditions[0].operator: does not apply to caseSlaPolicyDictionary, which can only be checked for a change: leave it out, set triggers_when to updated, and change to changedFrom or changedTo"]
      right = [for change in ["changedFrom", "changedTo"] : merge(var.updated, { conditions = [merge(var.of_a_policy, { change = change, values = ["Breached"] })] })]
    }

    # A blank, which can be the only value.
    blank_value_alone = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [{ property = "caseDescription", operator = "contains", values = [""] }], action = var.look }
      says  = ["conditions[0].values: must not hold a blank: write the value, or take it out if another is left"]
      right = [{ triggers_on = "case", case_types = ["Incident"], conditions = [{ property = "caseDescription", operator = "contains", values = ["payroll"] }], action = var.look }]
    }
    blank_value_beside_another = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [{ property = "caseDescription", operator = "contains", values = ["payroll", ""] }], action = var.look }
      says  = ["conditions[0].values: must not hold a blank: write the value, or take it out if another is left"]
      right = [{ triggers_on = "case", case_types = ["Incident"], conditions = [{ property = "caseDescription", operator = "contains", values = ["payroll"] }], action = var.look }]
    }

    # A group has room in the second of these, and not in the first.
    no_room_for_a_group = {
      wrong = { triggers_on = "case", case_types = ["Incident"], conditions = [{ any = [{}, var.high_severity] }], action = var.look }
      says  = ["conditions[0].any[0]: must be one check, with a property: this is the last of the three levels Graph takes, so there is no room for a group"]
      right = [{ triggers_on = "case", case_types = ["Incident"], conditions = [{ any = [var.high_severity, var.high_severity] }], action = var.look }]
    }
    room_for_a_group = {
      wrong = merge(var.alert, { match_all = false, conditions = [{ any = [{}, { property = "alertSeverity", values = ["High"] }] }] })
      says  = ["conditions[0].any[0]: must be one check, with a property, or one group, with any or all and nothing else"]
      right = [
        merge(var.alert, { match_all = false, conditions = [{ any = [{ property = "alertStatus", values = ["New"] }, { property = "alertSeverity", values = ["High"] }] }] }),
        merge(var.alert, { match_all = false, conditions = [{ any = [{ all = [{ property = "alertStatus", values = ["New"] }] }, { property = "alertSeverity", values = ["High"] }] }] }),
      ]
    }

    # The actions that a rule can have.
    action_of_an_incident = {
      wrong = merge(var.incident, { action = {} })
      says  = ["action: must be exactly one of create_case_tasks, run_playbook, send_case_email, update_case, and has none"]
      right = [for action in [var.look, var.alert.action, { send_case_email = { recipients = ["soc@example.com"] } }, { update_case = { summary = "Seen" } }] : merge(var.incident, { action = action })]
    }
    action_of_both_types = {
      wrong = merge(var.incident, { case_types = ["Incident", "Default"], action = {} })
      says  = ["action: must be exactly one of create_case_tasks, send_case_email, update_case, and has none"]
      right = [for action in [var.look, { send_case_email = { recipients = ["soc@example.com"] } }, { update_case = { description = "Seen" } }] : merge(var.incident, { case_types = ["Incident", "Default"], action = action })]
    }
    action_of_an_alert = {
      wrong = merge(var.alert, { action = {} })
      says  = ["action: must be exactly one of run_playbook, update_alert, and has none"]
      right = [for action in [var.alert.action, { update_alert = { status = "resolved", classification = "falsePositive", determination = "other" } }] : merge(var.alert, { action = action })]
    }
  }
}

run "says_what_to_do" {
  command = plan

  variables {
    automation_rules = { for name, case in var.cases : name => case.wrong }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition     = alltrue([for name, case in var.cases : jsonencode(concat(local.violations[name], local.computed_violations[name])) == jsonencode([for text in case.says : "automation_rules[\"${name}\"].${text}"])])
    error_message = "What a plan says should be what the next one takes. These say something else:\n${join("\n", flatten([for name, case in var.cases : concat(local.violations[name], local.computed_violations[name]) if jsonencode(concat(local.violations[name], local.computed_violations[name])) != jsonencode([for text in case.says : "automation_rules[\"${name}\"].${text}"])]))}"
  }
}

run "takes_it_when_it_is_done" {
  command = plan

  variables {
    automation_rules = merge([for name, case in var.cases : { for i, rule in case.right : "${name}_${i}" => rule }]...)
  }

  assert {
    condition     = length(msgraph_update_resource.this) == length(flatten([for case in var.cases : case.right])) && alltrue([for case in var.cases : length(case.right) > 0])
    error_message = "Each rule that does what the plan said should be planned."
  }
}
