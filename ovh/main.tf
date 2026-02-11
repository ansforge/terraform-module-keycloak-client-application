resource "keycloak_realm" "this" {
  for_each = local.realms_by_key
  realm    = each.key

  enabled      = true                                                                # true enables the realm
  display_name = lower("${each.value.application_name}_${each.value.environnement}") # Realm name displayed in the interface

  # Login
  login_with_email_allowed = true  # if true allows login with email
  registration_allowed     = false # false prevents self-registration
  reset_password_allowed   = true  # When true, a "forgot password" link will be displayed on the login page.

  # Configuration SMTP
  smtp_server {
    from     = "noreply@iam.dev.esante.gouv.fr" # (Required) The email address for the sender.
    host     = "smtp.tem.scw.cloud"             # (Required) The host of the SMTP server.
    port     = 587                              # (Optional) The port of the SMTP server (defaults to 25).
    starttls = true                             # When true, enables StartTLS. Defaults to false.
    auth {
      username = "smtp_user"     # (Required) The SMTP server username.
      password = "smtp_password" # (Required) The SMTP server password.
    }
  }

  # Tokens
  access_token_lifespan       = "30m0s" # (Optional) The amount of time an access token can be used before it expires.
  default_signature_algorithm = "RS256" # (Optional) Default algorithm used to sign tokens for the realm.
}

resource "keycloak_realm_events" "this" {
  for_each = local.realms_by_key
  realm_id = keycloak_realm.this[lower(each.key)].id

  # Events
  events_enabled               = true      # (Optional) When true, events from enabled_event_types are saved to the database, making them available through the admin console. Defaults to false.
  events_expiration            = "2592000" # (Optional) The amount of time in seconds events will be saved in the database. Defaults to 0 or never.
  admin_events_enabled         = true      # (Optional) When true, admin events are saved to the database, making them available through the admin console. Defaults to false.
  admin_events_details_enabled = false     # (Optional) When true, saved admin events will included detailed information for create/update requests. Defaults to false.
}

resource "keycloak_openid_client" "keycloak-appli-metier-client" {
  for_each = var.clients

  # Implicit dependency: referencing the realm id
  realm_id = keycloak_realm.this[lower(each.value.realm_name)].id


  access_type = "CONFIDENTIAL"

  # Setting / General settings
  enabled                   = true
  client_id                 = lower(each.value.client_id)
  name                      = "Client OIDC pour ${each.value.realm_name}"
  always_display_in_console = true

  # Setting / Access setting
  root_url = lower("https://${each.value.realm_name}.esante.gouv.fr")
  base_url = lower("https://${each.value.realm_name}.esante.gouv.fr")
  valid_redirect_uris = [
    lower("https://${each.value.realm_name}.esante.gouv.fr/callback"),
    lower("https://${each.value.realm_name}.esante.gouv.fr/sso")
  ]
  valid_post_logout_redirect_uris = [
    lower("https://${each.value.realm_name}.esante.gouv.fr")
  ]

  # Setting / Capability config
  standard_flow_enabled        = true
  direct_access_grants_enabled = true

  # Setting / Login setting
  consent_required = true

  # Advanced / Authentication flow overrides: retrieved from the authentication flow output
  authentication_flow_binding_overrides {
    browser_id = keycloak_authentication_flow.keycloak-appli-metier-authentication-flow[lower(each.value.realm_name)].id
  }
}

resource "keycloak_openid_client_scope" "keycloak-appli-metier-client-scope" {
  for_each = var.clients

  realm_id               = keycloak_realm.this[lower(each.value.realm_name)].id
  name                   = "groups"
  include_in_token_scope = true
  description            = "Client scope that will contain the groups to be included in the client's access token"
}

resource "keycloak_realm_default_client_scopes" "default_scopes" {
  for_each = local.realms_by_key
  realm_id = keycloak_realm.this[lower(each.key)].id

  default_scopes = [
    "acr",
    "basic",
    "profile",
    "email",
    "roles",
    "web-origins",
    "groups"
  ]
}

resource "keycloak_openid_client_default_scopes" "keycloak-appli-metier-client-default-scopes" {
  for_each = var.clients

  client_id = lower(keycloak_openid_client.keycloak-appli-metier-client[each.key].id)
  realm_id  = keycloak_realm.this[lower(each.value.realm_name)].id

  default_scopes = [
    "acr",
    "basic",
    "email",
    "profile",
    "roles",
    "web-origins",
    keycloak_openid_client_scope.keycloak-appli-metier-client-scope[each.key].name
  ]

  depends_on = [keycloak_openid_client.keycloak-appli-metier-client]
}

resource "keycloak_openid_client_optional_scopes" "keycloak-appli-metier-client-optional_scopes" {
  for_each = var.clients

  client_id = lower(keycloak_openid_client.keycloak-appli-metier-client[each.key].id)
  realm_id  = keycloak_realm.this[lower(each.value.realm_name)].id

  optional_scopes = []

  depends_on = [keycloak_openid_client.keycloak-appli-metier-client]
}

resource "keycloak_group" "keycloak-appli-metier-group" {

  # Transform to a list of objects, then recompose to a map for for_each
  for_each = {
    for clientsEtGroups in flatten([
      for client_key, client in var.clients : [
        for group_key, group_label in lookup(client, "groups", {}) : {
          client_key  = client_key
          realm_id    = client.realm_name
          group_key   = group_key
          group_label = group_label
        }
      ]
    ]) :
    "${clientsEtGroups.client_key}:${clientsEtGroups.group_key}" => clientsEtGroups
  }

  realm_id = keycloak_realm.this[lower(each.value.realm_id)].id        # (Required) The realm this group exists in.
  name     = lower("${each.value.realm_id}-${each.value.group_label}") # (Required) The name of the group: concatenation of the realm with the group label
}

resource "keycloak_role" "keycloak-appli-metier-role" {
  for_each = var.clients

  realm_id    = keycloak_realm.this[lower(each.value.realm_name)].id        # (Required) The realm this user belongs to.
  name        = lower("${each.value.realm_name}-access")                    # (Required) The name of the role
  description = "Grants access to the application ${each.value.realm_name}" # (Optional) The description of the role.
}

resource "keycloak_user" "keycloak-appli-metier-user" {
  for_each = var.utilisateurs

  realm_id   = keycloak_realm.this[lower(each.value.realm_name)].id # (Required) The realm this user belongs to.
  username   = lower(each.value.username)                           # (Required) The unique username of this user
  enabled    = true                                                 # (Optional) When false, this user cannot log in. Defaults to true.
  email      = each.value.email                                     # (Optional) The user's email.
  first_name = each.value.first_name                                # (Optional) The user's first name.
  last_name  = each.value.last_name                                 # (Optional) The user's last name.
  required_actions = [
    "CONFIGURE_TOTP",  # Configure an OTP application (MFA)
    "UPDATE_PASSWORD", # Change password on first use
    "VERIFY_EMAIL"     # Verify email on first login
  ]
}

resource "keycloak_user_groups" "keycloak-appli-metier-user-groups" {
  for_each = var.utilisateurs

  realm_id = keycloak_realm.this[lower(each.value.realm_name)].id  # (Required) The realm this group exists in.
  user_id  = keycloak_user.keycloak-appli-metier-user[each.key].id # (Required) The ID of the user this resource should manage groups for.

  # Find the client_key corresponding to the user's realm, then
  # build the key "<client_key>:<group_key>" to retrieve the group ID.
  group_ids = [
    for group_key in lookup(each.value, "groups", []) :
    keycloak_group.keycloak-appli-metier-group[
      "${element([for client_key, client in var.clients : client_key if lower(client.realm_name) == lower(each.value.realm_name)], 0)}:${group_key}"
    ].id
    if length([for client_key, client in var.clients : client_key if lower(client.realm_name) == lower(each.value.realm_name)]) > 0 &&
    contains(
      keys(keycloak_group.keycloak-appli-metier-group),
      "${element([for client_key, client in var.clients : client_key if lower(client.realm_name) == lower(each.value.realm_name)], 0)}:${group_key}"
    )
  ]


  # (Optional) Strict precondition: fail if an expected group does not exist
  lifecycle {
    # 1) There must be at least one client whose realm_name == user's realm
    precondition {
      condition     = length([for ck, c in var.clients : ck if lower(c.realm_name) == lower(each.value.realm_name)]) > 0
      error_message = "No client found for realm '${each.value.realm_name}' (user '${each.key}')."
    }

    # 2) All groups defined for the user must exist
    #    We explicitly display the list of missing groups in the message.
    precondition {
      condition = length([
        for group_key in lookup(each.value, "groups", []) :
        group_key
        if contains(
          keys(keycloak_group.keycloak-appli-metier-group),
          "${element([for ck, c in var.clients : ck if c.realm_name == each.value.realm_name], 0)}:${group_key}"
        )
      ]) == length(lookup(each.value, "groups", []))

      error_message = format(
        "Groups not found for user '%s' in realm '%s': %s",
        each.key,
        each.value.realm_name,
        join(", ", [
          for group_key in lookup(each.value, "groups", []) :
          group_key
          if !contains(
            keys(keycloak_group.keycloak-appli-metier-group),
            "${element([for ck, c in var.clients : ck if c.realm_name == each.value.realm_name], 0)}:${group_key}"
          )
        ])
      )
    }
  }
}

resource "keycloak_authentication_flow" "keycloak-appli-metier-authentication-flow" {
  for_each    = local.realms_by_key
  realm_id    = keycloak_realm.this[lower(each.key)].id                                 # (Required) The realm that the authentication flow exists in.
  alias       = "${each.key}-browser-access"                                            # (Required) The alias for this authentication flow.
  description = "Authentification à ${each.value.application_name} à partir du Browser" # (Optional) A description for the authentication flow.
}

resource "keycloak_authentication_subflow" "keycloak-appli-metier-authentication-subflow-filtrage-access-cookie" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                # (Required) The realm that the authentication subflow exists in.
  alias             = "${each.key}-filtrage-access-cookie"                                                   # (Required) The alias for this authentication subflow.
  parent_flow_alias = keycloak_authentication_flow.keycloak-appli-metier-authentication-flow[each.key].alias # (Required) The alias for the parent authentication flow.
  provider_id       = "basic-flow"                                                                           # (Optional) The type of authentication subflow to create. Valid choices include basic-flow, form-flow and client-flow. Defaults to basic-flow.
  description       = "step1 of authentication flow ${each.value.application_name}_${each.value.environnement}"
  requirement       = "ALTERNATIVE" # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 10
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-cookie" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                             # (Required) The realm that the authentication authentication exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-filtrage-access-cookie[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "auth-cookie"                                                                                                       # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                          # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 20                                                                                                                  # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}

resource "keycloak_authentication_subflow" "keycloak-appli-metier-authentication-subflow-filtrage-cookie-requis" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                             # (Required) The realm that the authentication subflow exists in.
  alias             = "${each.key}-filtrage-cookie-requis"                                                                                # (Required) The alias for this authentication subflow.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-filtrage-access-cookie[each.key].alias # (Required) The alias for the parent authentication flow.
  provider_id       = "basic-flow"                                                                                                        # (Optional) The type of authentication subflow to create. Valid choices include basic-flow, form-flow and client-flow. Defaults to basic-flow.
  description       = "Verify presence in cookie of access role for the application"
  requirement       = "CONDITIONAL" # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 30
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-condition-user-role" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                             # (Required) The realm that the authentication exectution exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-filtrage-cookie-requis[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "conditional-user-role"                                                                                             # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                          # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 40                                                                                                                  # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}

resource "keycloak_authentication_execution_config" "keycloak-appli-metier-authentication-execution-config-user-role" {
  for_each     = local.realms_by_key
  realm_id     = keycloak_realm.this[lower(each.key)].id # (Required) The realm that the authentication exectution exists in.
  execution_id = keycloak_authentication_execution.keycloak-appli-metier-authentication-execution-condition-user-role[each.key].id
  alias        = "${each.key}-Access Role Filtering-negate-"
  config = {
    condUserRole = "${each.key}-access"
    negate       = "true"
  }
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-deny-access" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                             # (Required) The realm that the authentication exectution exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-filtrage-cookie-requis[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "deny-access-authenticator"                                                                                         # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                          # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 50                                                                                                                  # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}

###
# Identity provider
###
resource "keycloak_authentication_subflow" "keycloak-appli-metier-authentication-subflow-identity-provider-redirector" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                # (Required) The realm that the authentication subflow exists in.
  alias             = "${each.key}-identity-provider-redirector"                                             # (Required) The alias for this authentication subflow.
  parent_flow_alias = keycloak_authentication_flow.keycloak-appli-metier-authentication-flow[each.key].alias # (Required) The alias for the parent authentication flow.
  provider_id       = "basic-flow"                                                                           # (Optional) The type of authentication subflow to create. Valid choices include basic-flow, form-flow and client-flow. Defaults to basic-flow.
  description       = "step2 of authentication flow for application ${each.value.application_name}_${each.value.environnement} redirecting to identity provider"
  requirement       = "ALTERNATIVE" # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 60
}

resource "keycloak_authentication_subflow" "keycloak-appli-metier-authentication-subflow-access-form" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                # (Required) The realm that the authentication subflow exists in.
  alias             = "${each.key}-acces-form"                                                               # (Required) The alias for this authentication subflow.
  parent_flow_alias = keycloak_authentication_flow.keycloak-appli-metier-authentication-flow[each.key].alias # (Required) The alias for the parent authentication flow.
  provider_id       = "basic-flow"                                                                           # (Optional) The type of authentication subflow to create. Valid choices include basic-flow, form-flow and client-flow. Defaults to basic-flow.
  description       = "step3: Username, password, otp and other auth forms."
  requirement       = "ALTERNATIVE" # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 70
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-auth-username-password-form" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                                   # (Required) The realm that the authentication execution exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-identity-provider-redirector[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "auth-username-password-form"                                                                                             # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                                # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 80                                                                                                                        # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}

resource "keycloak_authentication_subflow" "keycloak-appli-metier-authentication-subflow-form-verif-role-acces" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                # (Required) The realm that the authentication subflow exists in.
  alias             = "${each.key}-verif-role-acces"                                                         # (Required) The alias for this authentication subflow.
  parent_flow_alias = keycloak_authentication_flow.keycloak-appli-metier-authentication-flow[each.key].alias # (Required) The alias for the parent authentication flow.
  provider_id       = "basic-flow"                                                                           # (Optional) The type of authentication subflow to create. Valid choices include basic-flow, form-flow and client-flow. Defaults to basic-flow.
  description       = "step4: role access verification"
  requirement       = "CONDITIONAL" # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 90
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-condition-user-role-1st-login" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                            # (Required) The realm that the authentication execution exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-form-verif-role-acces[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "conditional-user-role"                                                                                            # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                         # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 100                                                                                                                # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}

resource "keycloak_authentication_execution_config" "keycloak-appli-metier-authentication-execution-config-user-role-1st-login" {
  for_each     = local.realms_by_key
  realm_id     = keycloak_realm.this[lower(each.key)].id # (Required) The realm the authentication execution exists in.
  execution_id = keycloak_authentication_execution.keycloak-appli-metier-authentication-execution-condition-user-role-1st-login[each.key].id
  alias        = "${each.key}-access-role-filtering-1st-login -negate-"
  config = {
    condUserRole = "keycloak-appli-metier-appli-acces"
    negate       = "true"
  }
}

resource "keycloak_authentication_execution" "keycloak-appli-metier-authentication-execution-deny-access-1st-login" {
  for_each          = local.realms_by_key
  realm_id          = keycloak_realm.this[lower(each.key)].id                                                                            # (Required) The realm the authentication execution exists in.
  parent_flow_alias = keycloak_authentication_subflow.keycloak-appli-metier-authentication-subflow-form-verif-role-acces[each.key].alias # (Required) The alias of the flow this execution is attached to.
  authenticator     = "deny-access-authenticator"                                                                                        # (Required) The name of the authenticator. This can be found by experimenting with the GUI and looking at HTTP requests within the network tab of your browser's development tools.
  requirement       = "REQUIRED"                                                                                                         # (Optional) The requirement setting, which can be one of REQUIRED, ALTERNATIVE, OPTIONAL, CONDITIONAL, or DISABLED. Defaults to DISABLED.
  priority          = 110                                                                                                                # (Optional) The authenticator priority. Lower values will be executed prior higher values (Only supported by Keycloak >= 25).
}
