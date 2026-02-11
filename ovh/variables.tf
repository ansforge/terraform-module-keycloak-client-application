variable "realms" {
  description = "Definition of the realm to create."
  type = map(object({
    application_name = string
    environnement    = string
    tags             = optional(map(string), {})
  }))
}

variable "clients" {
  description = "Definition of all clients to create."
  type = map(object({
    realm_name = string
    client_id  = string
    groups     = optional(map(string), {})
  }))
}

variable "utilisateurs" {
  description = "Definition of all users to create."
  type = map(object({
    realm_name = string
    username   = string
    first_name = string
    last_name  = string
    email      = string
    groups     = optional(list(string))
  }))
}
