# terraform-module-keycloak-client-application

Terraform module to manage Keycloak realms, clients, groups, users and roles.

## Description

This module creates and configures Keycloak realms with OpenID Connect (OIDC) clients, groups, and users. It provides a comprehensive solution for managing Keycloak identity and access management resources.

## Prerequisites

- Terraform >= 1.0.0
- Keycloak provider >= 5.5.0
- Keycloak server configured and accessible
- Appropriate authentication credentials for Keycloak

## Usage

### Minimal example

```hcl
module "keycloak" {
  source = "git::https://github.com/ansforge/terraform-module-keycloak-client-application.git?ref=ovh/v1.0.0"

  realms = {
    "my-realm" = {
      application_name = "my-app"
      environnement    = "dev"
      tags             = {}
    }
  }

  clients = {
    "my-client" = {
      realm_name = "my-realm"
      client_id  = "my-client-id"
      groups     = {}
    }
  }

  users = {
    "user1" = {
      realm_name = "my-realm"
      username   = "user.name"
      first_name = "User"
      last_name  = "Name"
      email      = "user.name@example.com"
      groups     = []
    }
  }
}
```

### Full example

```hcl
module "keycloak" {
  source = "git::https://github.com/ansforge/terraform-module-keycloak-client-application.git?ref=ovh/v1.0.0"

  realms = {
    "production" = {
      application_name = "production-app"
      environnement    = "prod"
      tags = {
        environment = "production"
        team        = "platform"
      }
    }
    "staging" = {
      application_name = "staging-app"
      environnement    = "staging"
      tags = {
        environment = "staging"
        team        = "platform"
      }
    }
  }

  clients = {
    "prod-client" = {
      realm_name = "production"
      client_id  = "prod-client-app"
      groups = {
        "admins"  = "Administrator group"
        "users"   = "Regular users group"
      }
    }
    "staging-client" = {
      realm_name = "staging"
      client_id  = "staging-client-app"
      groups     = {}
    }
  }

  users = {
    "admin-user" = {
      realm_name = "production"
      username   = "admin.user"
      first_name = "Admin"
      last_name  = "User"
      email      = "admin.user@example.com"
      groups     = ["admins"]
    }
    "regular-user" = {
      realm_name = "production"
      username   = "regular.user"
      first_name = "Regular"
      last_name  = "User"
      email      = "regular.user@example.com"
      groups     = ["users"]
    }
  }
}

output "realm_names" {
  value = module.keycloak.realm_name
}

output "client_ids" {
  value = module.keycloak.client_id
}

output "group_ids" {
  value = module.keycloak.group_id
}

output "role_ids" {
  value = module.keycloak.role_id
}
```

### Example with minimal user setup

```hcl
module "keycloak" {
  source = "git::https://github.com/ansforge/terraform-module-keycloak-client-application.git?ref=ovh/v1.0.0"

  realms = {
    "dev-realm" = {
      application_name = "dev-app"
      environnement    = "dev"
    }
  }

  clients = {
    "dev-client" = {
      realm_name = "dev-realm"
      client_id  = "dev-client"
    }
  }

  users = {}
}
```

## Variables

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `realms` | Definition of the realms to create | `map(object({ application_name = string, environnement = string, tags = optional(map(string)) }))` | `{}` | yes |
| `clients` | Definition of all OIDC clients to create | `map(object({ realm_name = string, client_id = string, groups = optional(map(string)) }))` | `{}` | yes |
| `users` | Definition of all users to create | `map(object({ realm_name = string, username = string, first_name = string, last_name = string, email = string, groups = optional(list(string)) }))` | `{}` | yes |

## Outputs

| Name | Description |
|------|-------------|
| `realm_name` | Map of realm names and their keys |
| `client_id` | Map of OIDC client IDs |
| `group_id` | Map of user group IDs |
| `role_id` | Map of role IDs |

## Realm Configuration Details

Each realm is configured with:

- **Basic Settings**: Display name based on application name and environment
- **Login Configuration**: Email-based login enabled, self-registration disabled, password reset available
- **SMTP Configuration**: Pre-configured for email notifications
- **Token Settings**: 30-minute access token lifespan, RS256 signature algorithm
- **Event Logging**: Events and admin events logging enabled for audit purposes

## Client Configuration Details

Each OpenID Connect client is configured with:

- **Access Type**: CONFIDENTIAL
- **Standard Flow**: Enabled for browser-based applications
- **Direct Access Grants**: Enabled for password-based authentication flows
- **Consent Required**: Yes
- **Default Redirect URIs**: Configured based on realm name
- **Scopes**: Includes groups scope for group membership in tokens

## License

See [LICENSE](LICENSE) in the repository.
