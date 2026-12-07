# Von Authentik mitgelieferte Objekte, die die Konfiguration verwendet.

data "authentik_flow" "default-provider-authorization-implicit-consent" {
  slug = "default-provider-authorization-implicit-consent"
}
data "authentik_flow" "default-provider-invalidation-flow" {
  slug = "default-provider-invalidation-flow"
}

data "authentik_certificate_key_pair" "default" {
  name = "authentik Self-signed Certificate"
}
data "authentik_flow" "default-invalidation-flow" {
  slug = "default-invalidation-flow"
}
