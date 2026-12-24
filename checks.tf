# check blocks run after every plan and apply and warn, without blocking, when a rule needs
# someone's attention. The hard rules are in locals.tf and fail the plan through the preconditions in
# main.tf.

# A rule stops running at its expiry. From then on Graph refuses every change to it, even switching it
# off, with the answer it gives to anything wrong in a trigger, so the reason is easy to miss. Failing
# the plan would hold up every other rule the day one lapses, so this only says so.
check "expiry_is_ahead" {
  assert {
    condition     = length(local.expired) == 0
    error_message = "The expiration_date_time of these rules has passed, so they no longer run, and Graph refuses to create them or to change anything in them, enabled included, in an answer that does not say the time has passed. To change one, move its time on or take it out in the same apply, and set enabled to false if it must not run again: ${join(", ", local.expired)}"
  }
}

# Graph does not ask for a name to be unique, but the portal then shows two rules alike.
check "names_are_unique" {
  assert {
    condition     = length(local.same_names) == 0
    error_message = "These rules share a display name, so the portal shows them alike: ${join("; ", local.same_names)}"
  }
}

# Graph refuses a product name that is not on a list of its own, in an answer that does not give the
# list. The names known to work may not be all of them, so another is a warning and not a refusal.
check "products_are_known" {
  assert {
    condition     = length(local.unknown_products) == 0
    error_message = "Graph takes only the product names on a list of its own, and may refuse these:\n  - ${join("\n  - ", local.unknown_products)}\nKnown to work: ${join(", ", local.product_names)}."
  }
}
