terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    msgraph = {
      source = "Microsoft/msgraph"
      # 0.6.0 is the first whose msgraph_resource_action can run on destroy alone, with headers,
      # which is how this module deletes a rule. CI validates and tests on it.
      version = ">= 0.6.0, < 1.0.0"
    }
  }
}
