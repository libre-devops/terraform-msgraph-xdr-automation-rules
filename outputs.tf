output "automation_rules" {
  description = <<DESC
Every rule this module manages, by key: its id, display name and Graph address, and what Graph
reports: when it was created and last changed, by whom, and its ETag, which changes with every edit.
What Graph reports is known once the rule is applied. The map is as a finished apply leaves it: after
one that failed it can still be the map from before. A resource with create_before_destroy must not read
this, because a rule can then be deleted right after it was written: it can read ids.
DESC
  value = {
    for key, body in local.bodies : key => {
      created_at   = try(tostring(msgraph_update_resource.this[key].output.created_at), null)
      created_by   = try(tostring(msgraph_update_resource.this[key].output.created_by), null)
      display_name = body.displayName
      etag         = try(tostring(msgraph_update_resource.this[key].output.etag), null)
      id           = local.ids[key]
      updated_at   = try(tostring(msgraph_update_resource.this[key].output.updated_at), null)
      updated_by   = try(tostring(msgraph_update_resource.this[key].output.updated_by), null)
      url          = local.urls[key]
    }
  }
}

output "ids" {
  description = <<DESC
Map of rule key to its id, the GUID in its Graph address, as a finished apply leaves it: after one that
failed it can name a rule that Graph does not have, or leave out one that is still there.
DESC
  value       = local.ids
}
