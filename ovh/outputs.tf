output "realm_name" {
  value = { for k, realm in keycloak_realm.this : k => realm.realm }
}

output "client_id" {
  description = "The client_id of OIDC clients"
  value       = { for k, client in keycloak_openid_client.keycloak-appli-metier-client : k => client.id }
}

output "group_id" {
  description = "The group_id of users"
  value       = { for k, group in keycloak_group.keycloak-appli-metier-group : k => group.id }
}

output "role_id" {
  description = "The role ids"
  value       = { for k, role in keycloak_role.keycloak-appli-metier-role : k => role.id }
}
