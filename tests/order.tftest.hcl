# What waits for what, and what a new id does. -target plans one resource and everything it waits for, so
# whatever is missing from that plan is not waited for.

mock_provider "msgraph" {}

variables {
  rule = {
    triggers_on = "case"
    case_types  = ["Incident"]
    match_all   = true
    action      = { create_case_tasks = [{ display_name = "Look" }] }
  }
}

# The other way round, an apply that is cancelled, or in which Graph refuses one rule, keeps the deletes of
# all the new rules out of the state, and removing those rules then leaves them running.
run "a_rule_waits_for_its_delete" {
  command = plan

  plan_options {
    target = [msgraph_update_resource.this]
  }

  variables {
    automation_rules = { tasks = var.rule }
  }

  assert {
    condition     = msgraph_resource_action.delete["tasks"].method == "DELETE"
    error_message = "A rule should wait for its delete."
  }
}

# Only the good rule is planned in the next two runs, and the mistake is in the other one. So a mistake in one
# rule holds back the writing of every other, also when it shows only during the apply.
run "a_rule_waits_for_the_checks_of_the_others" {
  command = plan

  plan_options {
    target = [msgraph_update_resource.this["good"]]
  }

  variables {
    automation_rules = { good = var.rule, wrong = merge(var.rule, { match_all = false }) }
  }

  expect_failures = [terraform_data.id]
}

run "a_delete_waits_for_the_checks_of_the_others" {
  command = plan

  plan_options {
    target = [msgraph_resource_action.delete["good"]]
  }

  variables {
    automation_rules = { good = var.rule, wrong = merge(var.rule, { match_all = false }) }
  }

  expect_failures = [terraform_data.id]
}

# A mocked resource that is only changed keeps its id, and one that is made again gets another, which is how
# the runs after this one tell the two apart.
run "made" {
  variables {
    automation_rules = { moved = var.rule, renamed = var.rule }
  }
}

run "a_new_id_makes_the_rule_again" {
  variables {
    automation_rules = {
      moved   = merge(var.rule, { id = "6db665e6-8294-47ee-ab0e-2036403cd730" })
      renamed = merge(var.rule, { display_name = "New words" })
    }
  }

  override_resource {
    target = msgraph_update_resource.this
    values = { id = "made in this run" }
  }

  assert {
    condition     = msgraph_update_resource.this["moved"].id == "made in this run" && msgraph_update_resource.this["renamed"].id != "made in this run"
    error_message = "A new id should make the rule again, which the provider would not do by itself, and any other change should not."
  }
}

# A delete that is replaced, by hand or by a new id, has deleted the rule. So the same apply has to make the rule
# again, and must not leave that to the next one.
run "a_delete_that_is_replaced_takes_its_rule_with_it" {
  plan_options {
    replace = [msgraph_resource_action.delete["renamed"]]
  }

  variables {
    automation_rules = {
      moved   = merge(var.rule, { id = "6db665e6-8294-47ee-ab0e-2036403cd730" })
      renamed = merge(var.rule, { display_name = "New words" })
    }
  }

  override_resource {
    target = msgraph_update_resource.this
    values = { id = "made after its delete" }
  }

  assert {
    condition     = msgraph_update_resource.this["renamed"].id == "made after its delete" && msgraph_update_resource.this["moved"].id != "made after its delete"
    error_message = "Only the rule whose delete is replaced should be made again."
  }
}
