locals {
  // Keep track of realms by their canonical key, which is used by clients
  realms_by_key = {
    for _, v in var.realms :
    // The key is the lowercased combination of application name and environment, which is used in client definitions
    lower("${v.application_name}_${v.environnement}") => v
  }
}
