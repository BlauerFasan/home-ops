# Soziale Quellen für runner-event (ADR 0009): Google und Facebook. Apple und Microsoft folgen.
#
# Beim Anbieter anmelden (Mensch), Redirect-URI jeweils genau:
#   Google:   https://auth.dsr.<domain>/source/oauth/callback/google/
#   Facebook: https://auth.dsr.<domain>/source/oauth/callback/facebook/
# Client-ID und Secret in secrets.sops.json unter google_client-id, google_client-secret,
# facebook_client-id, facebook_client-secret.
#
# Verknüpfen nur über eine bestätigte Mailadresse (ADR 0009, Prüfliste 2.1c.b):
# - Google: verknüpft über die Mailadresse, aber nur, wenn Google sie als bestätigt meldet.
#   Sonst gibt die Zuordnung keine Adresse weiter, es entsteht ein eigenes Konto.
# - Facebook: Ob Facebook die Adresse bestätigt, ist nicht geklärt. Deshalb kein Verknüpfen:
#   Gibt es die Adresse schon, lehnt Authentik die Anmeldung ab (email_deny), und
#   email_verified bleibt false. Entscheid des Menschen offen.
#
# Die Zuordnungen laufen auch bei späteren Logins und führen Adresse und Bestätigung nach.

# --- Flows der Quellen ---

# Bestehende Verbindung: direkt anmelden.
resource "authentik_flow" "runner-event-quelle-anmelden" {
  name        = "runner-event Quelle anmelden"
  title       = "Anmelden"
  slug        = "runner-event-quelle-anmelden"
  designation = "authentication"

  authentication = "require_unauthenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_flow_stage_binding" "runner-event-quelle-anmelden-anmelden" {
  target = authentik_flow.runner-event-quelle-anmelden.uuid
  stage  = authentik_stage_user_login.runner-event-anmelden.id
  order  = 10
}

# Neue Verbindung ohne passendes Konto: Konto anlegen und anmelden, ohne weiteres Formular
# (ADR 0009: nur Name und Mailadresse vom Anbieter).
resource "authentik_flow" "runner-event-quelle-registrierung" {
  name        = "runner-event Quelle Registrierung"
  title       = "Konto erstellen"
  slug        = "runner-event-quelle-registrierung"
  designation = "enrollment"

  authentication = "require_unauthenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_stage_user_write" "runner-event-quelle-konto" {
  name                     = "runner-event-quelle-konto"
  user_creation_mode       = "always_create"
  user_type                = "external"
  create_users_as_inactive = false
}

resource "authentik_flow_stage_binding" "runner-event-quelle-registrierung-konto" {
  target = authentik_flow.runner-event-quelle-registrierung.uuid
  stage  = authentik_stage_user_write.runner-event-quelle-konto.id
  order  = 10
}

resource "authentik_flow_stage_binding" "runner-event-quelle-registrierung-anmelden" {
  target = authentik_flow.runner-event-quelle-registrierung.uuid
  stage  = authentik_stage_user_login.runner-event-anmelden.id
  order  = 20
}

# --- Google ---

resource "authentik_property_mapping_source_oauth" "runner-event-google" {
  name       = "runner-event: Google, nur bestätigte Adresse"
  expression = <<-EOT
    adresse = (info.get("email") or "").strip()
    if adresse and info.get("email_verified") is True:
        return {
            "username": adresse,
            "email": adresse,
            "attributes": {"email_verified_address": adresse},
        }
    # Nicht bestätigt: keine Adresse, also auch kein Verknüpfen über die Adresse.
    return {
        "username": "google-" + str(info.get("sub")),
        "email": "",
    }
  EOT
}

resource "authentik_source_oauth" "google" {
  name            = "Google"
  slug            = "google"
  provider_type   = "google"
  consumer_key    = data.sops_file.secrets.data["google_client-id"]
  consumer_secret = data.sops_file.secrets.data["google_client-secret"]

  authentication_flow = authentik_flow.runner-event-quelle-anmelden.uuid
  enrollment_flow     = authentik_flow.runner-event-quelle-registrierung.uuid
  user_matching_mode  = "email_link"
  property_mappings   = [authentik_property_mapping_source_oauth.runner-event-google.id]

  promoted = true
}

# --- Facebook ---

resource "authentik_property_mapping_source_oauth" "runner-event-facebook" {
  name       = "runner-event: Facebook"
  expression = <<-EOT
    adresse = (info.get("email") or "").strip()
    # Stabiler Benutzername, die Adresse gilt nicht als bestätigt (kein email_verified_address).
    return {
        "username": "facebook-" + str(info.get("id")),
        "email": adresse,
    }
  EOT
}

resource "authentik_source_oauth" "facebook" {
  name            = "Facebook"
  slug            = "facebook"
  provider_type   = "facebook"
  consumer_key    = data.sops_file.secrets.data["facebook_client-id"]
  consumer_secret = data.sops_file.secrets.data["facebook_client-secret"]

  authentication_flow = authentik_flow.runner-event-quelle-anmelden.uuid
  enrollment_flow     = authentik_flow.runner-event-quelle-registrierung.uuid
  user_matching_mode  = "email_deny"
  property_mappings   = [authentik_property_mapping_source_oauth.runner-event-facebook.id]

  promoted = true
}
