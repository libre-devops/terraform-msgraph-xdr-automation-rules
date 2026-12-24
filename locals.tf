# -------------------------------------------------------------------------------------------------
# From input to request body: lay each rule's conditions out flat, build the condition tree and the
# action, and check every field against what Graph's automation rules accept. Every problem in a rule
# is collected into two lists of its own, which main.tf fails the plan on, so one run shows the
# problems of every rule.
# -------------------------------------------------------------------------------------------------

# ---- what Graph accepts --------------------------------------------------------------------------
locals {
  collection = "security/automation/rules"

  # The answers that must never be asked for again: the ones that worked, and the 404 for a rule that is gone.
  # Retried, that one stops every plan, and it goes on doing so after the expression has been taken out, because
  # the provider reads a rule with the expression that is in the state. The last line has the names in a rule.
  # The values are left out, because they may not be known yet.
  answers_not_to_retry = <<-TEXT
    GET https://graph.microsoft.com/${var.api_version}/${local.collection}/6db665e6-8294-47ee-ab0e-2036403cd730
    PATCH https://graph.microsoft.com/${var.api_version}/${local.collection}/6db665e6-8294-47ee-ab0e-2036403cd730
    DELETE https://graph.microsoft.com/${var.api_version}/${local.collection}/6db665e6-8294-47ee-ab0e-2036403cd730
    RESPONSE 200: 200 OK
    RESPONSE 201: 201 Created
    RESPONSE 204: 204 No Content
    ERROR CODE UNAVAILABLE
    Response contained no body
    RESPONSE 404: 404 Not Found
    ERROR CODE: notFound
    { "error": { "code": "notFound", "message": "The requested resource was not found.", "innerError": { "date": "", "request-id": "", "client-request-id": "" } } }
    ${join(" ", concat(local.names_in_a_rule, keys(local.properties)))}
  TEXT

  # Every name in a rule as Graph gives it back, but for the properties that a condition can check, which are
  # in a table of their own below.
  names_in_a_rule = [
    "@odata.context", "@odata.type", "id", "displayName", "tenantId", "eTag",
    "createdBy", "createdDateTime", "lastModifiedBy", "lastModifiedDateTime",
    "clientInfoType", "email", "name", "objectId", "userPrincipalName",
    "trigger", "isEnabled", "expirationDateTime", "triggersOn", "triggersWhen", "scopes",
    "conditions", "property", "operator", "propertyValues", "propertyPath", "changeType", "innerConditions", "caseType",
    "action", "actionProviderType", "actionType", "actionRequestPayload", "playbookId", "recipients",
    "status", "classification", "determination", "assignedTo", "caseStatusId", "closingNotes",
    "customFields", "fieldId", "value", "values", "valueDateTime", "description", "dueDateTime",
    "emailNotificationRecipients", "priority", "severity", "summary", "tags", "tasks",
  ]

  # Every condition and payload names its type, with this in front.
  type_prefix = "#microsoft.graph.security.automation."

  # Graph takes a GUID with or without its hyphens and gives it back as it was sent. The exceptions are
  # the workspaces and the custom fields an action sets: their ids come back in lower case with the
  # hyphens, and Graph refuses such a field without them. A rule's own id is plain text to Graph: in
  # capitals, or without its hyphens, it is another rule's. So the module never rewrites one.
  guid_pattern       = "^([0-9a-fA-F]{32}|[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})$"
  hyphenated_pattern = "^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$"
  email_pattern      = "^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$"

  # Graph takes a time in many forms and gives it back in UTC with Z, so any other form would show as a
  # change on every plan.
  time_form = "YYYY-MM-DD'T'hh:mm:ss'Z'"

  equality   = ["is", "isNot"]
  text       = ["contains", "doesNotContain"]
  membership = ["isAnyOf", "isNoneOf"]
  changes    = ["changed", "changedFrom", "changedTo"]

  # Every property a condition can check: the trigger it belongs to, the case type it exists on ("" for
  # both), the condition type that reads it, the operators that compare its value, and the changes an
  # updated case can report. Graph reads a custom field through its field type, which is not known
  # here, so caseCustomField lists the operators of them all.
  properties = merge(
    {
      alertAnalyticRuleId                = { on = "alert", case_type = "", type = "property", operators = local.equality, changes = [] }
      alertCustomDetectionName           = { on = "alert", case_type = "", type = "property", operators = local.equality, changes = [] }
      alertProductName                   = { on = "alert", case_type = "", type = "property", operators = local.equality, changes = [] }
      alertSeverity                      = { on = "alert", case_type = "", type = "property", operators = local.equality, changes = [] }
      alertStatus                        = { on = "alert", case_type = "", type = "property", operators = local.equality, changes = [] }
      alertTitle                         = { on = "alert", case_type = "", type = "property", operators = local.text, changes = [] }
      caseAlertProductName               = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] }
      caseAlertTitle                     = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] }
      caseAssignedTo                     = { on = "case", case_type = "", type = "property", operators = local.equality, changes = local.changes }
      caseClosingNotes                   = { on = "case", case_type = "Default", type = "property", operators = local.text, changes = local.changes }
      caseCustomField                    = { on = "case", case_type = "", type = "propertyDynamic", operators = concat(local.text, local.equality, ["isBefore", "isAfter", "isAnyOf"]), changes = local.changes }
      caseDescription                    = { on = "case", case_type = "", type = "property", operators = local.text, changes = local.changes }
      caseDisplayName                    = { on = "case", case_type = "", type = "property", operators = local.text, changes = local.changes }
      caseDueDate                        = { on = "case", case_type = "", type = "property", operators = ["is", "isBefore", "isAfter"], changes = [] }
      caseIncidentCategories             = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] }
      caseIncidentCustomDetectionRuleIds = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] }
      caseIncidentRelatedAnalyticRuleIds = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] }
      caseIncidentSeverity               = { on = "case", case_type = "Incident", type = "property", operators = local.equality, changes = local.changes }
      caseIncidentTags                   = { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = ["added"] }
      casePriority                       = { on = "case", case_type = "Default", type = "property", operators = local.equality, changes = local.changes }
      caseSlaPolicyDictionary            = { on = "case", case_type = "", type = "propertyDynamic", operators = [], changes = ["changedFrom", "changedTo"] }
      caseStatus                         = { on = "case", case_type = "", type = "property", operators = local.equality, changes = local.changes }
    },
    { for name in local.evidence : name => { on = "case", case_type = "Incident", type = "propertyArray", operators = local.membership, changes = [] } },
  )

  # What an incident's evidence holds. Every one is a list, read the same way.
  evidence = [
    "caseEvidenceAnalyzedMessageDeliveryAction", "caseEvidenceAnalyzedMessageDeliveryLocation",
    "caseEvidenceAnalyzedMessageP1Sender", "caseEvidenceAnalyzedMessageP2Sender",
    "caseEvidenceAnalyzedMessageRecipientEmailAddress", "caseEvidenceAnalyzedMessageSenderIp",
    "caseEvidenceAnalyzedMessageSubject", "caseEvidenceAzureResourceResourceId",
    "caseEvidenceAzureResourceSubscriptionId", "caseEvidenceCloudApplicationAppId",
    "caseEvidenceCloudApplicationDisplayName", "caseEvidenceDeviceAzureAdDeviceId",
    "caseEvidenceDeviceHostName", "caseEvidenceDeviceNTDomain", "caseEvidenceDeviceVersion",
    "caseEvidenceDnsDomainName", "caseEvidenceFileFileName", "caseEvidenceFileFilePath",
    "caseEvidenceFileHashValue", "caseEvidenceIoTDeviceDeviceId", "caseEvidenceIoTDeviceDeviceName",
    "caseEvidenceIoTDeviceDeviceType", "caseEvidenceIoTDeviceManufacturer",
    "caseEvidenceIoTDeviceModel", "caseEvidenceIoTDeviceOperatingSystem", "caseEvidenceIpIpAddress",
    "caseEvidenceMailboxDisplayName", "caseEvidenceMailboxPrimaryAddress", "caseEvidenceMailboxUpn",
    "caseEvidenceMalwareCategory", "caseEvidenceMalwareName",
    "caseEvidenceProcessProcessCommandLine", "caseEvidenceProcessProcessId",
    "caseEvidenceRegistryKeyRegistryKey", "caseEvidenceRegistryValueRegistryValue",
    "caseEvidenceUrlUrl", "caseEvidenceUserAadTenantId", "caseEvidenceUserAccountName",
    "caseEvidenceUserActiveDirectoryObjectGuid", "caseEvidenceUserAzureAdUserId",
    "caseEvidenceUserDomainName", "caseEvidenceUserUserPrincipalName", "caseEvidenceUserUserPuid",
    "caseEvidenceUserUserSid",
  ]

  # The two properties with an entry for each id: the input that names the entry, and what follows the
  # id in the path to its value.
  dynamic_paths = {
    caseCustomField         = { id = "field_id", end = "value" }
    caseSlaPolicyDictionary = { id = "sla_policy_id", end = "status" }
  }

  # In Graph's list of properties, but refused in every rule.
  reserved_properties = ["caseIncidentClassification", "caseIncidentLastModifiedBy"]

  # The only values these take.
  property_values = {
    alertSeverity = local.severities
    alertStatus   = ["New", "InProgress", "Resolved", "Dismissed"]
    caseIncidentCategories = [
      "Reconnaissance", "ResourceDevelopment", "InitialAccess", "Execution", "Persistence",
      "PrivilegeEscalation", "DefenseEvasion", "CredentialAccess", "Discovery", "LateralMovement",
      "Collection", "CommandAndControl", "Exfiltration", "Impact", "Exploit", "Evasion",
      "ImpairProcessControl", "InhibitResponseFunction", "SuspiciousActivity", "PreAttack",
    ]
    caseIncidentSeverity    = local.severities
    casePriority            = local.case_priorities
    caseSlaPolicyDictionary = ["Active", "AtRisk", "Breached", "Paused", "CompletedMet", "CompletedBreached"]
  }
  severities      = ["Informational", "Low", "Medium", "High"]
  case_priorities = ["veryLow", "low", "medium", "high", "critical"]

  # Graph takes product names from a list of its own that it does not publish. These are the ones known
  # to work, so checks.tf warns about another.
  product_properties = ["alertProductName", "caseAlertProductName"]
  product_names = [
    "Microsoft 365 Insider Risk Management", "Microsoft Data Loss Prevention",
    "Microsoft Defender for Cloud", "Microsoft Defender for Cloud Apps",
    "Microsoft Defender for Endpoint", "Microsoft Defender for Identity",
    "Microsoft Defender for IoT", "Microsoft Defender for Office 365", "Microsoft Defender XDR",
    "Microsoft Entra ID Protection", "Microsoft Sentinel", "Microsoft Threat Intelligence",
  ]

  # Graph's own spelling of each of those, by its lower case. It refuses some in any other case and
  # gives some back in this one, so the module sends every one this way, whatever case it was given in.
  spellings = {
    for property, names in merge(local.property_values, { for p in local.product_properties : p => local.product_names }) :
    property => { for name in names : lower(name) => name }
  }

  # Each action by its input name: Graph's name for it, and the triggers that can lead to it.
  actions = {
    create_case_tasks = { type = "createCaseTasks", on = ["case"] }
    run_playbook      = { type = "runPlaybook", on = ["alert", "case"] }
    send_case_email   = { type = "sendCaseEmail", on = ["case"] }
    update_alert      = { type = "updateAlert", on = ["alert"] }
    update_case       = { type = "updateCase", on = ["case"] }
  }

  # The determinations Graph takes with each classification, for the two actions that set them.
  determinations = {
    update_alert = {
      falsePositive                 = ["notMalicious", "notEnoughDataToValidate", "other"]
      informationalExpectedActivity = ["securityTesting", "confirmedActivity", "lineOfBusinessApplication", "other"]
      truePositive                  = ["malware", "unwantedSoftware", "multiStagedAttack", "compromisedAccount", "phishing", "maliciousUserActivity", "other"]
    }
    update_case = {
      falsePositive                 = ["notMalicious", "notEnoughDataToValidate", "other"]
      informationalExpectedActivity = ["securityTesting", "confirmedActivity", "lineOfBusinessApplication", "other"]
      truePositive                  = ["apt", "malware", "securityPersonnel", "unwantedSoftware", "multiStagedAttack", "compromisedAccount", "phishing", "maliciousUserActivity", "other"]
      unknown                       = ["unknown"]
    }
  }

  # What each action's plain fields take: one of these names, or text no longer than this. Some fields
  # of update_case exist on one case type only. determination has a check of its own, as it depends on
  # the classification.
  action_fields = {
    update_alert = {
      status         = { required = true, names = ["new", "inProgress", "resolved"] }
      classification = { required = true, names = keys(local.determinations.update_alert) }
      assigned_to    = { required = false, longest = 100 }
    }
    update_case = {
      assigned_to    = { required = false, longest = 150 }
      classification = { required = false, names = keys(local.determinations.update_case), case_type = "Incident" }
      closing_notes  = { required = false, longest = 5000, case_type = "Default" }
      description    = { required = false, longest = 5000 }
      display_name   = { required = false, longest = 150, nonblank = true }
      priority       = { required = false, names = local.case_priorities, case_type = "Default" }
      severity       = { required = false, names = ["informational", "low", "medium", "high"], case_type = "Incident" }
      summary        = { required = false, longest = 5000, case_type = "Incident" }
    }
    create_case_tasks = {
      display_name  = { required = true, longest = 150, nonblank = true }
      description   = { required = false, longest = 5000 }
      assigned_to   = { required = false, longest = 150 }
      priority      = { required = true, names = ["low", "medium", "high"] }
      status        = { required = true, names = ["new", "inProgress", "failed", "partiallyCompleted", "skipped", "completed"] }
      closing_notes = { required = false, longest = 5000 }
    }
  }
}

# ---- names and ids -------------------------------------------------------------------------------
# To Terraform, a test such as value != null is as sensitive as the value, and so is all of a for that is
# filtered by it. One address that the caller marks would then hide the action of every rule in the plan.
# Whether a value is given is no secret, so a test that would hide more than its value is nonsensitive().
locals {
  # What the resources are made for. A key is a name and no secret, and Terraform refuses to make anything
  # for a map that is sensitive as a whole.
  keys = nonsensitive(toset(keys(var.automation_rules)))

  names = { for key, rule in var.automation_rules : key => rule.display_name == null ? key : rule.display_name }

  # Graph takes the caller's GUID in the address, so the same key is the same rule in any tenant,
  # with or without state. Never change how it is worked out: every rule already deployed would be
  # deleted and created again under a new id.
  ids = {
    for key, rule in var.automation_rules : key => rule.id != null ? rule.id : uuidv5("url", "libre-devops/xdr-automation-rules/${key}")
  }

  urls = { for key, id in local.ids : key => "${local.collection}/${id}" }

  # The ids in one spelling. Graph would make a rule for each spelling of a GUID, but two of them in one
  # configuration are a slip.
  compared_ids = { for key, id in local.ids : key => lower(replace(id, "-", "")) }

  # Grouped by name, for the advisory check on rules the portal would show alike.
  keys_by_name = { for key, name in local.names : lower(trimspace(name)) => key... }

  # The one case type a rule is for, or "" for a rule that is for both or for alerts.
  case_types = { for key, rule in var.automation_rules : key => length(rule.case_types) == 1 ? rule.case_types[0] : "" }
}

# ---- conditions ----------------------------------------------------------------------------------
locals {
  # Every item of a rule's conditions by where it is, a level at a time, so that one expression checks
  # them all and one builds them all.
  level_1 = {
    for key, rule in var.automation_rules : key => { for i, item in rule.conditions : "conditions[${i}]" => item }
  }
  level_2 = {
    for key, items in local.level_1 : key => merge([
      for at, item in items : merge([
        for group in ["any", "all"] : { for i, inner in item[group] : "${at}.${group}[${i}]" => inner } if nonsensitive(try(item[group] != null, false))
      ]...)
    ]...)
  }
  level_3 = {
    for key, items in local.level_2 : key => merge([
      for at, item in items : merge([
        for group in ["any", "all"] : { for i, inner in item[group] : "${at}.${group}[${i}]" => inner } if nonsensitive(try(item[group] != null, false))
      ]...)
    ]...)
  }

  # What each item is. groups is empty for a check, and spec is its property's line in the table above.
  # asks is the change a check asks for or, when Graph does not report that one, those it can choose from.
  # It is empty for a plain comparison, which is all a check can be when Graph reports no change of its
  # property. An item that is wrong is still described here, and refused below.
  conditions = {
    for key, rule in var.automation_rules : key => {
      for at, item in merge(local.level_1[key], local.level_2[key], local.level_3[key]) : at => {
        item     = item
        groups   = [for group in ["any", "all"] : group if nonsensitive(try(item[group] != null, false))]
        property = try(coalesce(item.property), "")
        spec     = lookup(local.properties, try(coalesce(item.property), ""), null)
        operator = try(coalesce(item.operator), "is")
        change   = try(coalesce(item.change), null)
        asks = try([
          for change in local.properties[item.property].changes : change
          if change == coalesce(item.change) || !contains(local.properties[item.property].changes, coalesce(item.change))
        ], [])
        values = nonsensitive(item == null) ? [] : [for value in item.values : try(local.spellings[item.property][lower(value)], value)]
      }
    }
  }

  # The checks as Graph takes them. A list asked only what was added to it takes no values.
  checks = {
    for key, items in local.conditions : key => {
      for at, c in items : at => {
        for field, value in {
          "@odata.type"  = "${local.type_prefix}${c.spec == null ? "property" : c.spec.type}${c.change == null ? "" : "Changed"}Condition"
          property       = c.property
          operator       = c.operator
          propertyPath   = contains(keys(local.dynamic_paths), c.property) ? format("%v.%s", c.item[local.dynamic_paths[c.property].id], local.dynamic_paths[c.property].end) : null
          propertyValues = c.change == "added" ? null : c.values
          changeType     = c.change
        } : field => value if nonsensitive(value != null)
      } if length(c.groups) == 0
    }
  }

  # The groups, from the inside out: one on the second level holds checks, and one on the first holds
  # checks and those.
  inner_groups = {
    for key, items in local.level_2 : key => {
      for at, item in items : at => {
        "@odata.type"   = "${local.type_prefix}groupCondition"
        operator        = local.conditions[key][at].groups[0] == "any" ? "or" : "and"
        innerConditions = [for i, _ in item[local.conditions[key][at].groups[0]] : local.checks[key]["${at}.${local.conditions[key][at].groups[0]}[${i}]"]]
      } if length(local.conditions[key][at].groups) > 0
    }
  }
  outer_groups = {
    for key, items in local.level_1 : key => {
      for at, item in items : at => {
        "@odata.type"   = "${local.type_prefix}groupCondition"
        operator        = local.conditions[key][at].groups[0] == "any" ? "or" : "and"
        innerConditions = [for i, _ in item[local.conditions[key][at].groups[0]] : merge(local.checks[key], local.inner_groups[key])["${at}.${local.conditions[key][at].groups[0]}[${i}]"]]
      } if length(local.conditions[key][at].groups) > 0
    }
  }

  # The top of the tree. A case rule must say which case types it is for, so the module writes that
  # check from case_types and puts it first.
  nodes = {
    for key, rule in var.automation_rules : key => concat(
      rule.triggers_on != "case" ? [] : [{
        "@odata.type"  = "${local.type_prefix}propertyCondition"
        property       = "caseType"
        operator       = "is"
        propertyValues = rule.case_types
      }],
      [for i, _ in rule.conditions : merge(local.checks[key], local.outer_groups[key])["conditions[${i}]"]],
    )
  }

  # One node is the root by itself, as in Microsoft's examples. More go in a group that needs them all.
  roots = {
    for key, nodes in local.nodes : key => {
      none = null
      one  = length(nodes) == 0 ? null : nodes[0]
      many = { "@odata.type" = "${local.type_prefix}groupCondition", operator = "and", innerConditions = nodes }
    }[length(nodes) == 0 ? "none" : length(nodes) == 1 ? "one" : "many"]
  }
}

# ---- actions and bodies --------------------------------------------------------------------------
locals {
  # The actions a rule has, by input name. The checks below refuse any number but one.
  chosen = { for key, rule in var.automation_rules : key => nonsensitive([for name, action in rule.action : name if action != null]) }

  # The ones it could have, for the message that asks for one.
  possible = {
    for key, rule in var.automation_rules : key => [
      for name, takes in local.actions : name
      if !contains(["alert", "case"], rule.triggers_on) || contains(takes.on, rule.triggers_on) && (name != "run_playbook" || rule.triggers_on == "alert" || local.case_types[key] == "Incident")
    ]
  }

  # What each action sends, without its type. Graph keeps a stored value that a change leaves out, so
  # every field goes out each time, as null or an empty list when it is not set. A list of tasks
  # replaces the stored one whole, and a task's unset fields still go out, so that one filled in by
  # hand shows in the plan. An action that is not known yet leaves only its own rule's payload unknown.
  payloads = {
    for key, rule in var.automation_rules : key => merge(concat(
      [for action in [rule.action.run_playbook] : {
        playbookId = action.playbook_id
      } if nonsensitive(action != null)],
      [for action in [rule.action.update_alert] : {
        status         = action.status
        classification = action.classification
        determination  = action.determination
        assignedTo     = action.assigned_to
      } if nonsensitive(action != null)],
      [for action in [rule.action.send_case_email] : {
        recipients = action.recipients
      } if nonsensitive(action != null)],
      [for action in [rule.action.update_case] : {
        assignedTo     = action.assigned_to
        caseStatusId   = action.case_status_id
        classification = action.classification
        closingNotes   = action.closing_notes
        customFields = [
          for id, field in action.custom_fields : merge(
            { fieldId = lower(id) },
            {
              text      = { "@odata.type" = "${local.type_prefix}customFieldString", value = field.text }
              options   = { "@odata.type" = "${local.type_prefix}customFieldOptions", values = field.options }
              number    = { "@odata.type" = "${local.type_prefix}customFieldNumber", value = field.number }
              date_time = { "@odata.type" = "${local.type_prefix}customFieldDateTime", valueDateTime = field.date_time }
            }[concat([for kind, value in field : kind if value != null], ["text"])[0]],
          ) if nonsensitive(field != null)
        ]
        description                 = action.description
        determination               = action.determination
        displayName                 = action.display_name
        dueDateTime                 = action.due_date_time
        emailNotificationRecipients = action.email_notification_recipients
        priority                    = action.priority
        severity                    = action.severity
        summary                     = action.summary
        tags                        = action.tags
      } if nonsensitive(action != null)],
      [for action in [rule.action.create_case_tasks] : {
        tasks = [
          for task in action : {
            displayName  = task.display_name
            description  = task.description
            assignedTo   = task.assigned_to
            priority     = task.priority
            status       = task.status
            dueDateTime  = task.due_date_time
            closingNotes = task.closing_notes
          } if nonsensitive(task != null)
        ]
      } if nonsensitive(action != null)],
    )...)
  }

  # The whole rule. An alert rule for every workspace, and every case rule, has no scopes. Graph gives
  # scopes back in lower case.
  bodies = {
    for key, rule in var.automation_rules : key => {
      displayName = local.names[key]
      trigger = {
        isEnabled          = rule.enabled
        expirationDateTime = rule.expiration_date_time
        triggersOn         = rule.triggers_on
        triggersWhen       = rule.triggers_when
      }
      conditions = local.roots[key]
      action = {
        actionProviderType = "microsoft"
        actionType         = length(local.chosen[key]) == 0 ? null : local.actions[local.chosen[key][0]].type
        actionRequestPayload = merge(
          { "@odata.type" = length(local.chosen[key]) == 0 ? null : "${local.type_prefix}${local.actions[local.chosen[key][0]].type}ActionPayload" },
          local.payloads[key],
        )
      }
      scopes = rule.triggers_on == "alert" ? [for id in rule.workspace_ids : try(lower(id), id)] : []
    }
  }
}

# ---- check ---------------------------------------------------------------------------------------
locals {
  a_guid            = "a GUID, such as 6db665e6-8294-47ee-ab0e-2036403cd730"
  a_hyphenated_guid = "a GUID with its hyphens, such as 6db665e6-8294-47ee-ab0e-2036403cd730"
  a_time            = "a time in UTC written like 2027-06-30T17:00:00Z, with no offset or fraction"

  # Every check and group, the case type, and the group the module puts around more than one of them.
  node_counts = {
    for key, rule in var.automation_rules : key => length(local.conditions[key]) + (rule.triggers_on == "case" ? 1 : 0) + (length(local.nodes[key]) > 1 ? 1 : 0)
  }

  # The actions with plain fields, tasks one by one.
  forms = {
    for key, rule in var.automation_rules : key => concat(
      [for name in ["update_alert", "update_case"] : { at = "action.${name}", action = name, given = rule.action[name] } if rule.action[name] != null],
      [for i, task in rule.action.create_case_tasks == null ? [] : rule.action.create_case_tasks : { at = "action.create_case_tasks[${i}]", action = "create_case_tasks", given = task }],
    )
  }

  custom_fields = { for key, rule in var.automation_rules : key => rule.action.update_case == null ? {} : rule.action.update_case.custom_fields }

  # The way on from a field of update_case that only one case type has. A field that both have needs none.
  case_type_of_a_field = {
    for type in ["", "Default", "Incident"] : type => "is for ${type} cases only. Set case_types to [${type}] if the rest of the rule allows it, or leave it out if the action still sets something"
  }

  # The shape of each rule, and the names it takes from a list: what the configuration settles by
  # itself. at is the field, wrong says whether it is a problem, and say is what to write instead. Whoever
  # does all that one plan says must not be refused again by the next, so say offers only what fits the
  # rest of the rule, or says what has to fit. tests/advice.tftest.hcl does what they say.
  problems = {
    for key, rule in var.automation_rules : key => flatten([
      { at = "triggers_on", wrong = !contains(["alert", "case"], rule.triggers_on), say = "must be alert or case. An alert rule also needs workspace_ids or tenant_wide, and a case rule case_types" },
      { at = "triggers_when", wrong = rule.triggers_on != "alert" && !contains(["created", "updated"], rule.triggers_when), say = "must be created or updated" },
      { at = "triggers_when", wrong = rule.triggers_on == "alert" && rule.triggers_when != "created", say = "must be created for an alert rule: only a case can trigger a rule when it is updated" },
      { at = "tenant_wide", wrong = rule.triggers_on == "case" && rule.tenant_wide, say = "is for alert rules: a case rule covers every case of its case_types" },
      { at = "case_types", wrong = rule.triggers_on == "alert" && length(rule.case_types) > 0, say = "is for case rules: an alert rule takes workspace_ids or tenant_wide" },
      {
        # An empty item in YAML is null, which sort() cannot take.
        at    = "case_types"
        wrong = rule.triggers_on == "case" && !contains(["Default", "Incident", "Default,Incident"], join(",", sort([for type in rule.case_types : type == null ? "" : type])))
        say   = "must be Incident, Default or both, each once"
      },
      {
        at    = "conditions"
        wrong = length(rule.conditions) == 0 && !rule.match_all
        say   = "must have at least one item. To act on every alert or case the rule covers, set match_all to true instead. Terraform drops a key it does not know, so a misspelt conditions would otherwise do that without a word"
      },
      { at = "match_all", wrong = rule.match_all && length(rule.conditions) > 0, say = "is for a rule with no conditions: leave out one or the other" },
      { at = "conditions", wrong = local.node_counts[key] > 50, say = "make ${local.node_counts[key]} nodes, and Graph takes 50, counting each check, each group, the case type and the group around them all: split the rule" },
      { at = "conditions", wrong = length([for c in local.conditions[key] : c if c.property == "caseSlaPolicyDictionary"]) > 1, say = "check more than one SLA policy, and Graph takes one in a rule: split the rule" },

      # Every item of the conditions, whatever it is. room is whether it could be a group.
      [for at, c in local.conditions[key] : [for room in [contains(keys(local.level_1[key]), at) || contains(keys(local.level_2[key]), at) && rule.triggers_on == "alert" && length(rule.conditions) == 1] : [
        {
          at    = at
          wrong = length(c.groups) + (c.property == "" ? 0 : 1) != 1 || length(c.groups) == 1 && (c.item.operator != null || c.change != null)
          say   = room ? "must be one check, with a property, or one group, with any or all and nothing else" : "must be one check, with a property: this is the last of the three levels Graph takes, so there is no room for a group"
        },
        { at = at, wrong = anytrue([for group in c.groups : length(c.item[group]) == 0]), say = "must have at least one item in its group" },
        {
          at    = at
          wrong = length(c.groups) > 0 && !room
          say   = "is a group in a group, one level more than the three Graph takes, counting the list of conditions. Only an alert rule whose one condition is a group has room: split the rule"
        },
        {
          at    = "${at}.property"
          wrong = c.property != "" && c.spec == null
          say = c.property == "caseType" ? "caseType is not for a check: in a case rule it comes from case_types. Leave this check out, with any group that is then empty. If the rule then has no conditions, set match_all to true, and it acts on every alert or case it covers" : (
            contains(local.reserved_properties, c.property) ? "${c.property} is in Graph's list of properties, but Graph refuses it in every rule" : "${c.property} is not a property a rule can check: the README lists them"
          )
        },
      ]]],

      # The checks, against their property's line in the table.
      [for at, c in local.conditions[key] : [
        { at = "${at}.property", wrong = c.spec.on != rule.triggers_on, say = "${c.property} is for rules with triggers_on set to ${c.spec.on}. Set that if the rest of the rule allows it, or give this check a rule of its own" },
        { at = "${at}.property", wrong = rule.triggers_on == "case" && c.spec.case_type != "" && c.spec.case_type != local.case_types[key], say = "${c.property} is for ${c.spec.case_type} cases only. Set case_types to [${c.spec.case_type}] if the rest of the rule allows it, or give this check a rule of its own" },
        { at = "${at}.property", wrong = rule.triggers_on == "case" && c.spec.type == "propertyDynamic" && local.case_types[key] == "", say = "${c.property} belongs to one case type, so case_types must name just one" },
        {
          at    = "${at}.change"
          wrong = c.change != null && !contains(c.spec.changes, c.change)
          say   = length(c.spec.changes) == 0 ? "must be left out: Graph does not report a change of ${c.property}" : "must be ${join(" or ", c.spec.changes)} for ${c.property}${contains(c.spec.changes, "changed") ? ". changed takes no values, and the others need some" : ""}"
        },
        { at = "${at}.change", wrong = length(c.asks) > 0 && rule.triggers_when != "updated", say = "needs triggers_when set to updated" },
        { at = "${at}.operator", wrong = length(c.asks) > 0 && c.operator != "is", say = "must be left out with change" },
        {
          at    = "${at}.operator"
          wrong = length(c.asks) == 0 && !contains(c.spec.operators, c.operator)
          say   = length(c.spec.operators) == 0 ? "does not apply to ${c.property}, which can only be checked for a change: leave it out, set triggers_when to updated, and change to ${join(" or ", c.spec.changes)}" : "must be one of ${join(", ", c.spec.operators)} for ${c.property}, not ${c.operator}"
        },
      ] if c.spec != null],

      { at = "action", wrong = length(local.chosen[key]) != 1, say = "must be exactly one of ${join(", ", local.possible[key])}, and has ${length(local.chosen[key]) == 0 ? "none" : join(", ", local.chosen[key])}" },
      [for name in local.chosen[key] :
        { at = "action.${name}", wrong = contains(["alert", "case"], rule.triggers_on) && !contains(local.actions[name].on, rule.triggers_on), say = "is for rules with triggers_on set to ${local.actions[name].on[0]}. Set that if the rest of the rule allows it, or choose another action" }
      ],
      { at = "action.run_playbook", wrong = rule.action.run_playbook != null && rule.triggers_on == "case" && local.case_types[key] != "Incident", say = "takes an alert or an incident case. In a case rule, set case_types to [Incident] if the rest of the rule allows it, or choose another action" },
      { at = "action.create_case_tasks", wrong = rule.action.create_case_tasks != null && (length(rule.action.create_case_tasks) == 0 || length(rule.action.create_case_tasks) > 10), say = "must be 1 to 10 tasks" },

      [for form in local.forms[key] : [
        for field, takes in local.action_fields[form.action] : [
          {
            at    = "${form.at}.${field}"
            wrong = try(form.given[field], null) == null ? takes.required : !contains(takes.names, form.given[field])
            say   = "must be one of ${join(", ", takes.names)}"
          },
          {
            at    = "${form.at}.${field}"
            wrong = try(form.given[field], null) != null && try(takes.case_type != local.case_types[key], false)
            say   = local.case_type_of_a_field[try(takes.case_type, "")]
          },
        ] if can(takes.names)
      ]],

      # A determination goes with a classification. update_alert needs both, and update_case can have a
      # classification alone.
      [for form in local.forms[key] : [
        for fits in [local.determinations[form.action]] : {
          at    = "${form.at}.determination"
          wrong = form.given.determination == null ? form.action == "update_alert" : !contains(lookup(fits, coalesce(form.given.classification, "-"), []), form.given.determination)
          say = contains(keys(fits), coalesce(form.given.classification, "-")) ? "must be one of ${join(", ", fits[form.given.classification])} with classification ${form.given.classification}" : (
            "needs a classification that it goes with: ${join(", ", [for name, all in fits : "${name} (${join(", ", all)})"])}${form.action == "update_case" ? ". Or leave it out if the action still sets something" : ""}"
          )
        }
      ] if can(local.determinations[form.action])],
      { at = "action.update_case.determination", wrong = rule.action.update_case != null && try(rule.action.update_case.determination, null) != null && local.case_types[key] != "Incident", say = local.case_type_of_a_field["Incident"] },
    ])
  }

  # Terraform hides a message with anything sensitive in it. So a problem quotes keys, and names such
  # as a property's, but never an id, an address or a text, and can be shown whatever it was found in.
  violations = nonsensitive({
    for key, found in local.problems : key => nonsensitive([for p in found : "automation_rules[\"${key}\"].${p.at}: ${p.say}" if p.wrong])
  })
}

# ---- check what may be known only at apply -------------------------------------------------------
locals {
  # The same, for what a caller may take from a resource in the same run: ids, times, addresses, text,
  # custom fields and the values of a condition. While one is unknown, so is its rule's list, and
  # Terraform checks that at apply, before any rule is written.
  computed_problems = {
    for key, rule in var.automation_rules : key => flatten([
      { at = "id", wrong = !can(regex(local.guid_pattern, local.ids[key])), say = "must be ${local.a_guid}" },
      { at = "display_name", wrong = !can(regex("\\S", local.names[key])) || length(local.names[key]) > 200, say = "must not be blank or longer than 200 characters. It is the key when not given" },
      { at = "expiration_date_time", wrong = rule.expiration_date_time != null && !try(formatdate(local.time_form, rule.expiration_date_time) == rule.expiration_date_time, false), say = "must be ${local.a_time}" },
      {
        at    = "workspace_ids"
        wrong = rule.triggers_on == "alert" && (length(rule.workspace_ids) > 0) == rule.tenant_wide
        say   = rule.tenant_wide ? "cannot go with tenant_wide, which covers every workspace: leave out one or the other" : "must name at least one workspace. For every workspace, set tenant_wide to true instead"
      },
      { at = "workspace_ids", wrong = rule.triggers_on == "case" && length(rule.workspace_ids) > 0, say = "is for alert rules: a case rule covers every case of its case_types" },
      {
        at    = "workspace_ids"
        wrong = !alltrue([for id in rule.workspace_ids : can(regex(local.hyphenated_pattern, id))]) || length(distinct(local.bodies[key].scopes)) != length(local.bodies[key].scopes)
        say   = "must be workspace GUIDs with their hyphens, each once"
      },

      [for at, c in local.conditions[key] : [
        { at = "${at}.values", wrong = c.property == "" && length(c.groups) > 0 && length(c.values) > 0, say = "is for a check, not a group" },
        [for property, path in local.dynamic_paths : {
          at    = "${at}.${path.id}"
          wrong = c.property == property ? !can(regex(local.guid_pattern, c.item[path.id])) : c.item != null && c.item[path.id] != null
          say   = c.property == property ? "must be ${local.a_guid}" : "is for ${property} only"
        }],
      ]],
      [for at, c in local.conditions[key] : [
        { at = "${at}.values", wrong = length(c.asks) > 0 && alltrue([for change in c.asks : contains(["changed", "added"], change)]) && length(c.values) > 0, say = "must be left out with change set to ${join(" or ", c.asks)}, which matches any change" },
        { at = "${at}.values", wrong = alltrue([for change in c.asks : contains(["changedFrom", "changedTo"], change)]) && length(c.values) == 0, say = "must have at least one value" },
        {
          # With one of these on its end, a time as it is, a time without an offset and a date are each a
          # whole time.
          at = "${at}.values"
          wrong = (c.property == "caseDueDate" || c.change == null && contains(["isBefore", "isAfter"], c.operator)) && (length(c.values) > 1 || !alltrue([
            for value in c.values : anytrue([for end in ["", "Z", "T00:00:00Z"] : can(timecmp("${value}${end}", "${value}${end}"))])
          ]))
          say = "must be one date or time, such as 2027-06-30 or 2027-06-30T17:00:00Z"
        },
        { at = "${at}.values", wrong = anytrue([for value in c.values : !can(regex("\\S", value))]), say = "must not hold a blank: write the value, or take it out if another is left" },
        {
          at    = "${at}.values"
          wrong = contains(keys(local.property_values), c.property) && !alltrue([for value in c.values : contains(local.property_values[c.property], coalesce(value, "-"))])
          say   = "must be from ${join(", ", lookup(local.property_values, c.property, []))}"
        },
        { at = "${at}.values", wrong = c.property == "caseStatus" && !alltrue([for value in c.values : can(regex(local.guid_pattern, value))]), say = "must be the status's id, ${local.a_guid}, not its name" },
      ] if c.spec != null],

      [for form in local.forms[key] : [
        for field, takes in local.action_fields[form.action] : [
          {
            at    = "${form.at}.${field}"
            wrong = try(form.given[field], null) == null ? takes.required : length(form.given[field]) > takes.longest || can(takes.nonblank) && !can(regex("\\S", form.given[field]))
            say   = can(takes.nonblank) ? "must not be blank or longer than ${takes.longest} characters" : "must be at most ${takes.longest} characters"
          },
          {
            at    = "${form.at}.${field}"
            wrong = try(form.given[field], null) != null && try(takes.case_type != local.case_types[key], false)
            say   = local.case_type_of_a_field[try(takes.case_type, "")]
          },
        ] if can(takes.longest)
      ]],
      [for form in local.forms[key] : {
        at    = "${form.at}.due_date_time"
        wrong = try(form.given.due_date_time, null) != null && !try(formatdate(local.time_form, form.given.due_date_time) == form.given.due_date_time, false)
        say   = "must be ${local.a_time}"
      }],
      { at = "action.run_playbook.playbook_id", wrong = rule.action.run_playbook != null && !can(regex(local.guid_pattern, rule.action.run_playbook.playbook_id)), say = "must be ${local.a_guid}" },
      {
        at    = "action.send_case_email.recipients"
        wrong = rule.action.send_case_email != null && (length(rule.action.send_case_email.recipients) == 0 || length(rule.action.send_case_email.recipients) > 50 || !alltrue([for who in rule.action.send_case_email.recipients : can(regex(local.email_pattern, who))]))
        say   = "must be 1 to 50 email addresses"
      },
      {
        at    = "action.update_case.email_notification_recipients"
        wrong = rule.action.update_case != null && (length(rule.action.update_case.email_notification_recipients) > 30 || !alltrue([for who in rule.action.update_case.email_notification_recipients : can(regex(local.email_pattern, who))]))
        say   = "must be at most 30 email addresses"
      },
      { at = "action.update_case.case_status_id", wrong = rule.action.update_case != null && rule.action.update_case.case_status_id != null && !can(regex(local.guid_pattern, rule.action.update_case.case_status_id)), say = "must be the status's id, ${local.a_guid}, not its name" },
      {
        at    = "action.update_case.tags"
        wrong = rule.action.update_case != null && (length(rule.action.update_case.tags) > 30 || anytrue([for tag in rule.action.update_case.tags : !can(regex("\\S", tag)) || length(trimspace(tag)) > 50]))
        say   = "must be at most 30 tags, each of 1 to 50 characters"
      },
      { at = "action.update_case.tags", wrong = rule.action.update_case != null && try(length(rule.action.update_case.tags) > 0, false) && local.case_types[key] != "Incident", say = local.case_type_of_a_field["Incident"] },

      { at = "action.update_case.custom_fields", wrong = length(local.custom_fields[key]) > 0 && local.case_types[key] == "", say = "belong to one case type: name just one in case_types, or leave them out if the action still sets something" },
      { at = "action.update_case.custom_fields", wrong = length(distinct([for id, _ in local.custom_fields[key] : lower(id)])) != length(local.custom_fields[key]), say = "name one field twice" },
      [for id, field in local.custom_fields[key] : [
        { at = "action.update_case.custom_fields[\"${id}\"]", wrong = !can(regex(local.hyphenated_pattern, id)), say = "must have the field's id as its key, ${local.a_hyphenated_guid}" },
        { at = "action.update_case.custom_fields[\"${id}\"]", wrong = field == null || length([for kind, value in field : kind if value != null]) != 1, say = "must have exactly one of text, options, number and date_time" },
      ]],
      [for id, field in local.custom_fields[key] : [
        { at = "action.update_case.custom_fields[\"${id}\"].text", wrong = field.text != null && length(field.text) > 500, say = "must be at most 500 characters" },
        { at = "action.update_case.custom_fields[\"${id}\"].options", wrong = field.options != null && (length(field.options) == 0 || !alltrue([for option in field.options : can(regex("\\S", option)) && length(option) <= 500])), say = "must have at least one value, each of 1 to 500 characters" },
        { at = "action.update_case.custom_fields[\"${id}\"].number", wrong = field.number != null && (field.number < 0 || field.number > 2147483647 || floor(field.number) != field.number), say = "must be a whole number from 0 to 2147483647" },
        { at = "action.update_case.custom_fields[\"${id}\"].date_time", wrong = field.date_time != null && !try(formatdate(local.time_form, field.date_time) == field.date_time, false), say = "must be ${local.a_time}" },
      ] if field != null],
      {
        at    = "action.update_case"
        wrong = rule.action.update_case != null && alltrue([for field, value in rule.action.update_case : contains(["null", "[]", "{}"], jsonencode(value)) if field != "email_notification_recipients"])
        say   = "must set at least one field of the case: telling email_notification_recipients changes nothing by itself"
      },
    ])
  }

  computed_violations = nonsensitive({
    for key, found in local.computed_problems : key => nonsensitive([for p in found : "automation_rules[\"${key}\"].${p.at}: ${p.say}" if p.wrong])
  })
}

# ---- advise --------------------------------------------------------------------------------------
locals {
  # For checks.tf: the keys of the rules whose expiry has passed. plantimestamp() and not timestamp(),
  # which is unknown at plan.
  expired = nonsensitive([
    for key, rule in var.automation_rules : key
    if rule.expiration_date_time != null && try(timecmp(rule.expiration_date_time, plantimestamp()) <= 0, false)
  ])

  # The keys of the rules that share a name.
  same_names = nonsensitive([for name, keys in local.keys_by_name : join(", ", keys) if length(keys) > 1])

  # Where a check asks for a product by a name that is not among the ones known to work.
  unknown_products = nonsensitive(flatten([
    for key, items in local.conditions : [
      for at, c in items : [
        for i, value in c.values : "automation_rules[\"${key}\"].${at}.values[${i}]" if can(regex("\\S", value)) && !contains(local.product_names, value)
      ] if contains(local.product_properties, c.property)
    ]
  ]))
}
