# Each rule's own checks, and its id. Every rule has its own entry because Terraform cannot read a list
# that holds one unknown value: with one list for all the rules, the id of a workspace made in the same
# run would hide the mistakes in every other rule.
resource "terraform_data" "id" {
  for_each = local.keys

  # Kept so that a change of id replaces the rule below. The provider would plan it as a change in
  # place, and then fail on an id it did not expect.
  input = local.ids[each.key]

  lifecycle {
    precondition {
      condition     = length(local.violations[each.key]) == 0
      error_message = "${length(local.violations[each.key])} automation rule problem(s):\n  - ${join("\n  - ", local.violations[each.key])}"
    }

    # What another resource may make in the same run. While one of these is unknown, Terraform leaves
    # this precondition for the apply, and the one above still reports at plan.
    precondition {
      condition     = length(local.computed_violations[each.key]) == 0
      error_message = "${length(local.computed_violations[each.key])} automation rule problem(s) in ids, times, text or values:\n  - ${join("\n  - ", local.computed_violations[each.key])}"
    }

    # Two rules with one id would write over each other. Each rule compares its own id with the others',
    # so an id that is not known yet does not hide two others that are the same: anytrue() needs one match.
    precondition {
      condition     = !anytrue([for key, id in local.compared_ids : key != each.key && id == local.compared_ids[each.key]])
      error_message = "1 automation rule problem(s):\n  - automation_rules[\"${each.key}\"].id: is the id of another rule too, and each rule needs its own"
    }
  }
}

# The delete. msgraph_update_resource leaves what it wrote in place when it is destroyed, so this
# sends Graph's DELETE when a rule leaves the configuration, the stack is destroyed, or the id
# changes, and does nothing at any other time. Graph refuses a delete without If-Match, and * deletes
# the rule whatever its version.
#
# It is made before its rule, and the rule depends on it, because Terraform orders whole resources and
# not their entries. The other way round, one rule that Graph refused, or an apply that was cancelled,
# would keep the delete of every new rule out of the state. Removing those rules, or destroying the
# stack, would then leave them running in Defender and report success. This way round every rule that
# Graph took can be deleted. One that it never took fails its delete with a 404 until the delete is
# taken out of the state, as the README shows.
resource "msgraph_resource_action" "delete" {
  for_each = local.keys

  resource_url = local.urls[each.key]
  method       = "DELETE"
  when         = "destroy"
  api_version  = var.api_version
  headers      = { "If-Match" = "*" }

  retry = length(coalesce(var.retry_error_message_regex, [])) == 0 ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
  }

  lifecycle {
    # The provider replaces this resource when api_version changes, and replacing it is a delete:
    # moving to v1.0 must not delete every rule. A change of retry or timeouts it plans as an update
    # that then fails to apply. So the delete keeps all three as they were when the rule was created.
    ignore_changes = [api_version, retry, timeouts]
  }

  depends_on = [terraform_data.id]
}

# One automation rule per entry. Graph's PATCH on a rule's own address creates the rule when the id
# is new and changes it when it is not, keeping whatever the request leaves out.
# msgraph_update_resource sends the whole rule each time, nulls included, so a field taken out of
# the configuration is cleared. It reads the rule back on every plan, so a change made in the portal
# shows as a change to put back, and a rule deleted there is created again under the same id.
resource "msgraph_update_resource" "this" {
  for_each = local.keys

  url                     = local.urls[each.key]
  api_version             = var.api_version
  body                    = local.bodies[each.key]
  update_method           = "PATCH"
  ignore_missing_property = var.ignore_missing_property

  # Graph gives a person's user principal name, and for an application may give only its object id.
  response_export_values = {
    created_at = "createdDateTime"
    created_by = "createdBy.userPrincipalName || createdBy.name || createdBy.objectId"
    etag       = "eTag"
    updated_at = "lastModifiedDateTime"
    updated_by = "lastModifiedBy.userPrincipalName || lastModifiedBy.name || lastModifiedBy.objectId"
  }

  retry = length(coalesce(var.retry_error_message_regex, [])) == 0 ? null : { error_message_regex = var.retry_error_message_regex }

  timeouts {
    create = var.timeouts.create
    delete = var.timeouts.delete
    read   = var.timeouts.read
    update = var.timeouts.update
  }

  lifecycle {
    # The id, and the delete too: after an apply with -target the new id can be in the state already while this
    # rule still has the old one, and a delete that is replaced by hand takes the rule with it.
    replace_triggered_by = [terraform_data.id[each.key], msgraph_resource_action.delete[each.key]]
  }

  # The delete waits for every check above, so this does too.
  depends_on = [msgraph_resource_action.delete]
}
