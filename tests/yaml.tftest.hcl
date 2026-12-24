# The YAML that comes with the module, planned with a mocked msgraph provider: no cloud, no
# credentials. The examples and the valid fixtures are decoded and passed straight in, the module
# refuses the broken fixtures as the schema does, and the schema is held to the module's own keys and
# to the tables in locals.tf.

mock_provider "msgraph" {}

variables {
  schema = jsondecode(file("schema/automation-rules.schema.json"))["$defs"]
  valid  = merge([for file in fileset("tests/fixtures/valid", "*.yaml") : yamldecode(file("tests/fixtures/valid/${file}")).automation_rules]...)
}

run "minimal_example" {
  command = plan

  module {
    source = "./examples/minimal"
  }

  assert {
    condition     = keys(output.automation_rules) == ["high_severity_incident_tasks"] && output.automation_rules["high_severity_incident_tasks"].display_name == "LDO: first tasks for high-severity incidents"
    error_message = "The minimal example should make the one rule in its file."
  }
}

run "complete_example" {
  command = plan

  module {
    source = "./examples/complete"
  }

  assert {
    condition     = keys(output.ids) == ["email_when_severity_becomes_high", "prioritise_phishing_cases", "resolve_authorised_test_alerts", "serious_endpoint_incident_tasks"] && keys(output.automation_rules) == keys(output.ids)
    error_message = "The complete example should make every rule in its folder."
  }
}

# The example sets tenant_wide to false when workspaces are named. The module refuses both together.
run "complete_example_for_one_workspace" {
  command = plan

  module {
    source = "./examples/complete"
  }

  variables {
    workspace_ids = ["11111111-1111-1111-1111-111111111111"]
  }

  assert {
    condition     = length(output.ids) == 4
    error_message = "Naming a workspace should leave every rule in place."
  }
}

# The same files straight into the module, to see what they would send.
run "examples_do_not_act_on_their_own" {
  command = plan

  variables {
    automation_rules = merge([for file in fileset("examples", "*/automation/*.yaml") : yamldecode(file("examples/${file}")).automation_rules]...)
  }

  assert {
    condition     = length(msgraph_update_resource.this) == 5 && alltrue([for rule in msgraph_update_resource.this : rule.body.action.actionType == "createCaseTasks" || !rule.body.trigger.isEnabled])
    error_message = "An example rule that resolves, changes or emails should be off. Only the ones that add tasks may run."
  }

  assert {
    condition     = toset([for rule in msgraph_update_resource.this : rule.body.action.actionType]) == toset(["createCaseTasks", "sendCaseEmail", "updateAlert", "updateCase"])
    error_message = "The examples should show every action that needs nothing made in Defender first."
  }
}

run "valid_fixtures" {
  command = plan

  variables {
    automation_rules = var.valid
  }

  assert {
    condition     = msgraph_update_resource.this["every_key"].body.trigger == { isEnabled = false, expirationDateTime = "2099-06-30T17:00:00Z", triggersOn = "alert", triggersWhen = "created" } && jsonencode(msgraph_update_resource.this["every_key"].body.scopes) == jsonencode(["11111111-1111-1111-1111-111111111111", "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"])
    error_message = "A rule read from YAML should reach the module as it is written."
  }

  assert {
    condition = jsonencode([
      msgraph_update_resource.this["update_default_cases"].body.conditions.innerConditions[5].innerConditions[1].propertyValues,
      msgraph_update_resource.this["update_default_cases"].body.action.actionRequestPayload.customFields[1].value,
    ]) == jsonencode([["3"], 0])
    error_message = "A number in YAML should be text in a condition and a number in a custom field."
  }

  # Graph gives back every name that it was sent. A new one belongs in local.names_in_a_rule.
  assert {
    condition     = length(setsubtract(flatten(regexall("\"([^\"]+)\":", jsonencode(values(local.bodies)))), regexall("\\S+", local.answers_not_to_retry))) == 0
    error_message = "A retry expression should be tested against every name in a rule. These are missing: ${join(", ", setsubtract(flatten(regexall("\"([^\"]+)\":", jsonencode(values(local.bodies)))), regexall("\\S+", local.answers_not_to_retry)))}"
  }

  assert {
    condition = length(setsubtract(
      flatten([
        [for key in keys(var.schema.rule.properties) : "rule.${key}"],
        [for key in keys(var.schema.item.properties) : "item.${key}"],
        [for name, action in var.schema.action.properties : [for key in keys(try(action.properties, var.schema.task.properties)) : "${name}.${key}"]],
        [for key in keys(var.schema.custom_field.properties) : "custom_field.${key}"],
      ]),
      flatten([for rule in var.valid : [
        [for key in keys(rule) : "rule.${key}"],
        [for item in try(rule.conditions, []) : [for part in flatten([item, try(item.any, item.all, [])]) : [for key in keys(part) : "item.${key}"]]],
        [for name, action in rule.action : [for part in flatten([action]) : [for key in keys(part) : "${name}.${key}"]]],
        [for field in try(rule.action.update_case.custom_fields, {}) : [for key in keys(field) : "custom_field.${key}"]],
      ]]),
    )) == 0
    error_message = "The valid fixtures should use every key the schema has."
  }

  assert {
    condition     = length(setsubtract(setsubtract(keys(local.properties), local.evidence), flatten([for items in values(local.conditions) : [for item in values(items) : item.property]]))) == 0
    error_message = "The valid fixtures should check every property but those of an incident's evidence, which are alike."
  }

  assert {
    condition = jsonencode({
      rule            = keys(var.schema.rule.properties)
      item            = keys(var.schema.item.properties)
      group_item      = keys(var.schema.group_item.properties)
      action          = keys(var.schema.action.properties)
      run_playbook    = keys(var.schema.action.properties.run_playbook.properties)
      send_case_email = keys(var.schema.action.properties.send_case_email.properties)
      update_alert    = keys(var.schema.action.properties.update_alert.properties)
      update_case     = keys(var.schema.action.properties.update_case.properties)
      custom_field    = keys(var.schema.custom_field.properties)
      task            = keys(var.schema.task.properties)
      }) == jsonencode({
      rule            = keys(var.automation_rules["every_key"])
      item            = keys(var.automation_rules["every_key"].conditions[0])
      group_item      = keys(var.automation_rules["every_key"].conditions[0].any[0])
      action          = keys(var.automation_rules["every_key"].action)
      run_playbook    = keys(var.automation_rules["playbook_for_incidents"].action.run_playbook)
      send_case_email = keys(var.automation_rules["email_about_incidents"].action.send_case_email)
      update_alert    = keys(var.automation_rules["every_key"].action.update_alert)
      update_case     = keys(var.automation_rules["update_default_cases"].action.update_case)
      custom_field    = keys(var.automation_rules["update_default_cases"].action.update_case.custom_fields["77777777-7777-7777-7777-777777777777"])
      task            = keys(var.automation_rules["tasks_on_both_types"].action.create_case_tasks[0])
    })
    error_message = "The schema should have the keys of the module's input, no more and no fewer. Terraform drops a key its type does not have without a word."
  }

  # The type has the third level four times, once for each kind of group in each kind of group.
  assert {
    condition = alltrue([
      for item in [
        var.automation_rules["every_key"].conditions[0].any[1].all[0], var.automation_rules["every_key"].conditions[0].any[2].any[0],
        var.automation_rules["groups_in_all"].conditions[0].all[0].any[0], var.automation_rules["groups_in_all"].conditions[0].all[1].all[0],
      ] : toset(keys(item)) == setsubtract(keys(var.schema.group_item.properties), ["any", "all"])
    ])
    error_message = "A check should have the same keys in each of the four. One that is missing there is dropped without a word, and isNot then becomes is."
  }
}

# Every broken fixture but five, which Terraform cannot be given or cannot see the mistake in: two have
# no rules, two lack an argument the type requires, and a key the type does not have is dropped. A
# misspelt conditions is dropped too, and the module sees that by what is left.
run "broken_fixtures" {
  command = plan

  variables {
    automation_rules = {
      for file in fileset("tests/fixtures/broken", "*.yaml") : trimsuffix(file, ".yaml") => yamldecode(file("tests/fixtures/broken/${file}")).automation_rules.triage
      if !contains(["empty.yaml", "rule-misspelt-key.yaml", "rule-without-action.yaml", "rule-without-trigger.yaml", "unknown-section.yaml"], file)
    }
  }

  expect_failures = [terraform_data.id]

  assert {
    condition     = length(var.automation_rules) == length(fileset("tests/fixtures/broken", "*.yaml")) - 5 && alltrue([for name in keys(var.automation_rules) : length(concat(local.violations[name], local.computed_violations[name])) == 1])
    error_message = "Each broken fixture should give one problem. These give none, or more:\n${join("\n", [for name in keys(var.automation_rules) : name if length(concat(local.violations[name], local.computed_violations[name])) != 1])}"
  }
}

# The schema repeats the tables of locals.tf, so that an editor and a pipeline can check a file without
# Terraform. A change to one alone fails here.
run "schema_matches_the_tables" {
  command = plan

  assert {
    condition = jsonencode({
      alert = sort(var.schema.alert_conditions.items.properties.property.enum)
      case  = sort(concat(var.schema.case_conditions.items.properties.property.then.enum, var.schema.case_conditions.items.properties.property.else.else.enum))
    }) == jsonencode({ for on in ["alert", "case"] : on => sort([for name, takes in local.properties : name if takes.on == on]) })
    error_message = "The schema and local.properties should list the same properties for each kind of rule."
  }

  # Evidence is matched by a pattern in the schema, every other property by its name.
  assert {
    condition = jsonencode({
      for name, takes in local.properties : name => toset(flatten([
        for check in var.schema.check.allOf : try(check.then.properties.operator.enum, check.then.else.properties.operator.enum, [])
        if contains(try(check.if.properties.property.enum, []), name) || can(regex(check.if.properties.property.pattern, name))
      ]))
    }) == jsonencode({ for name, takes in local.properties : name => toset(takes.operators) })
    error_message = "The schema and local.properties should give each property the same operators."
  }

  assert {
    condition = alltrue([for name, takes in local.properties : takes.case_type == (
      can(regex(var.schema.no_incident_properties.items.properties.property.not.pattern, name)) ? "Incident" : contains(var.schema.no_default_properties.items.properties.property.not.enum, name) ? "Default" : ""
    )])
    error_message = "The schema and local.properties should give each property the same case type."
  }

  assert {
    condition = jsonencode({
      for name, takes in local.properties : name => toset(flatten([
        for check in var.schema.check.allOf : try(
          check.then.properties.change.enum,
          { "#/$defs/value_change" = var.schema.value_change.properties.change.enum, "#/$defs/tag_added" = [var.schema.tag_added.properties.change.const] }[check.then.then["$ref"]],
          [],
        ) if contains(try(check.if.properties.property.enum, []), name) || can(regex(check.if.properties.property.pattern, name))
      ]))
    }) == jsonencode({ for name, takes in local.properties : name => toset(takes.changes) })
    error_message = "The schema and local.properties should give each property the same changes."
  }

  # The schema has no use for the type. It follows from the rest of the line.
  assert {
    condition     = alltrue([for name, takes in local.properties : takes.type == (contains(keys(local.dynamic_paths), name) ? "propertyDynamic" : takes.operators == local.membership ? "propertyArray" : "property")])
    error_message = "A property with an entry for each id is propertyDynamic, one compared with isAnyOf and isNoneOf is propertyArray, and every other is property."
  }

  assert {
    condition = jsonencode({
      for name in keys(local.properties) : name => toset(flatten([
        for check in var.schema.check.allOf : try(check.then.properties.values.items.enum, []) if contains(try(check.if.properties.property.enum, []), name)
      ]))
      }) == jsonencode({
      for name in keys(local.properties) : name => toset(flatten([
        for value in lookup(local.property_values, name, []) : [for first in [lower(substr(value, 0, 1)), upper(substr(value, 0, 1))] : "${first}${substr(value, 1, -1)}"]
      ]))
    })
    error_message = "The schema should take each value of local.property_values, as it is and with the case of its first letter changed."
  }

  assert {
    condition = jsonencode({
      for action in keys(local.determinations) : action => {
        for pair in var.schema.action.properties[action].allOf : pair.if.properties.classification.const => pair.then.properties.determination.enum if can(pair.if.properties.classification.const)
      }
    }) == jsonencode(local.determinations)
    error_message = "The schema and local.determinations should pair the same determinations with each classification."
  }

  assert {
    condition = jsonencode({
      for action, fields in local.action_fields : action => {
        for field, takes in fields : field => jsonencode(try(
          var.schema.action.properties[action].properties[field].enum, var.schema.action.properties[action].properties[field].maxLength,
          var.schema.task.properties[field].enum, var.schema.task.properties[field].maxLength,
        ))
      }
    }) == jsonencode({ for action, fields in local.action_fields : action => { for field, takes in fields : field => jsonencode(try(takes.names, takes.longest)) } })
    error_message = "The schema and local.action_fields should take the same names and lengths."
  }

  assert {
    condition = jsonencode({
      rule_name   = var.schema.rule.properties.display_name.maxLength
      recipients  = var.schema.action.properties.send_case_email.properties.recipients.maxItems
      people_told = var.schema.action.properties.update_case.properties.email_notification_recipients.maxItems
      tags        = [var.schema.action.properties.update_case.properties.tags.maxItems, var.schema.action.properties.update_case.properties.tags.items.maxLength]
      tasks       = var.schema.action.properties.create_case_tasks.maxItems
      text        = var.schema.custom_field.properties.text.maxLength
      options     = var.schema.custom_field.properties.options.items.maxLength
      number      = [var.schema.custom_field.properties.number.minimum, var.schema.custom_field.properties.number.maximum]
    }) == jsonencode({ rule_name = 200, recipients = 50, people_told = 30, tags = [30, 50], tasks = 10, text = 500, options = 500, number = [0, 2147483647] })
    error_message = "The schema should have the limits that the module checks."
  }

  assert {
    condition = {
      id            = var.schema.guid.pattern
      status        = var.schema.case_status_id.pattern
      workspace     = var.schema.workspace_id.pattern
      custom_fields = join(" ", keys(var.schema.action.properties.update_case.properties.custom_fields.patternProperties))
      email         = var.schema.email.pattern
    } == { id = local.guid_pattern, status = local.guid_pattern, workspace = local.hyphenated_pattern, custom_fields = local.hyphenated_pattern, email = local.email_pattern }
    error_message = "The schema should hold ids and addresses to the patterns in locals.tf."
  }

  assert {
    condition = alltrue([for name in local.product_names : anytrue([
      for check in var.schema.check.allOf : strcontains(check.then.properties.values.description, name) if try(check.if.properties.property.enum, []) == local.product_properties
    ])])
    error_message = "The schema should name every product in local.product_names."
  }
}
