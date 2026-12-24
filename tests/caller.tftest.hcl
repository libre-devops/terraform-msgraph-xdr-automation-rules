# What the README gives a caller for a test of their own configuration, used here on an example.

mock_provider "msgraph" {}

run "plan" {
  command = plan

  module {
    source = "./examples/minimal"
  }

  assert {
    condition     = keys(output.automation_rules) == ["high_severity_incident_tasks"]
    error_message = "The rule for high-severity incidents should be planned."
  }
}
