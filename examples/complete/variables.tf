variable "workspace_ids" {
  description = <<DESC
GUIDs of the Log Analytics workspaces to use in place of tenant_wide: true. Empty, the default, leaves
every rule as its file has it.
DESC
  type        = list(string)
  default     = []
  nullable    = false
}
