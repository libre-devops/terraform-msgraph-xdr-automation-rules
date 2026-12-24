# Rules whose ids, text and values come from another resource in the same run, so none of them is
# known at plan. Display names, expiries and product names are left known, because terraform test
# counts a check block it cannot evaluate yet as a failure, where a plan does not.
terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    msgraph = {
      source  = "Microsoft/msgraph"
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}

resource "terraform_data" "made" {
  for_each = {
    field     = "33333333-3333-3333-3333-333333333333"
    playbook  = "22222222-2222-2222-2222-222222222222"
    policy    = "55555555-5555-5555-5555-555555555555"
    rule      = "6db665e6-8294-47ee-ab0e-2036403cd730"
    status    = "88888888-8888-8888-8888-888888888888"
    text      = "Made in the same run"
    time      = "2099-06-30T17:00:00Z"
    who       = "soc@example.com"
    workspace = "11111111-1111-1111-1111-111111111111"
  }

  input = each.value
}

module "xdr_automation_rules" {
  source = "../.."

  automation_rules = {
    alert = {
      triggers_on   = "alert"
      workspace_ids = [terraform_data.made["workspace"].output]
      conditions    = [{ property = "alertAnalyticRuleId", values = [terraform_data.made["rule"].output] }]
      action        = { run_playbook = { playbook_id = terraform_data.made["playbook"].output } }
    }

    case = {
      id            = terraform_data.made["rule"].output
      triggers_on   = "case"
      triggers_when = "updated"
      case_types    = ["Default"]
      conditions = [
        { property = "caseStatus", values = [terraform_data.made["status"].output] },
        { property = "caseCustomField", field_id = terraform_data.made["field"].output, values = [terraform_data.made["text"].output] },
        { any = [{ property = "caseSlaPolicyDictionary", sla_policy_id = terraform_data.made["policy"].output, change = "changedTo", values = ["Breached"] }] },
      ]
      action = {
        update_case = {
          assigned_to                   = terraform_data.made["who"].output
          closing_notes                 = terraform_data.made["text"].output
          due_date_time                 = terraform_data.made["time"].output
          email_notification_recipients = [terraform_data.made["who"].output]
        }
      }
    }

    email = {
      triggers_on = "case"
      case_types  = ["Incident"]
      match_all   = true
      action      = { send_case_email = { recipients = [terraform_data.made["who"].output] } }
    }
  }
}

output "automation_rules" {
  description = "The rules, as the module gives them."
  value       = module.xdr_automation_rules.automation_rules
}
