# A rule that closes alerts by itself hides them from people, so it should be narrow and end one day. In an HCP
# Terraform or Terraform Enterprise policy set these check every rule a plan writes to security/automation/rules with
# msgraph_update_resource, whichever module or resource block it comes from.
policy {
  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource_policy "msgraph_update_resource" "automation_rule_that_resolves_alerts_has_conditions" {
  enforcement_level = "advisory"

  # Graph takes the address in any case, with a slash in front or not.
  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "security/automation/rules/")

  locals {
    # A rule that is switched off closes nothing. One that does not say whether it is on counts as on.
    is_enabled = core::try(attrs.body.trigger.isEnabled, null) != false
    resolves   = core::try(attrs.body.action.actionRequestPayload.status, null) == "resolved"
    # Every condition says its type, which is known even while the values it compares with are not.
    has_conditions = core::try(attrs.body.conditions["@odata.type"], null) != null
  }

  enforce {
    condition     = local.is_enabled && local.resolves ? local.has_conditions : true
    error_message = "Set conditions, so that the rule closes only the alerts it is meant for. With none it closes every new alert it covers. Leave this warning if that is meant (match_all in the Libre DevOps module)."
  }
}

resource_policy "msgraph_update_resource" "automation_rule_that_resolves_alerts_expires" {
  enforcement_level = "advisory"

  # Graph takes the address in any case, with a slash in front or not.
  filter = core::startswith(core::lower(core::trimprefix(attrs.url, "/")), "security/automation/rules/")

  locals {
    # A rule that is switched off closes nothing. One that does not say whether it is on counts as on.
    is_enabled = core::try(attrs.body.trigger.isEnabled, null) != false
    resolves   = core::try(attrs.body.action.actionRequestPayload.status, null) == "resolved"
    expires    = core::try(attrs.body.trigger.expirationDateTime, null) != null
  }

  enforce {
    condition     = local.is_enabled && local.resolves ? local.expires : true
    error_message = "Set expirationDateTime in trigger (expiration_date_time in the Libre DevOps module), so that the rule does not go on closing alerts after the reason for it has passed. Without a time it never ends."
  }
}
