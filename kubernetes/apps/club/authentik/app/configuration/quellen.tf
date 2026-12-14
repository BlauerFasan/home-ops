# Soziale Quellen für runner-event (ADR 0009): nur Google. Apple, Microsoft und Facebook
# weggelassen (ADR 0009, Ergänzung 09.12.2026).
#
# Beim Anbieter anmelden (Mensch), Redirect-URI jeweils genau:
#   Google:   https://auth.dsr.<domain>/source/oauth/callback/google/
# Client-ID und Secret in secrets.sops.json unter google_client-id und google_client-secret.
#
# Konten werden nie zusammengeführt (ADR 0009, Ergänzung 09.12.2026, Pre-Hijacking):
# - Google: schreibt die Adresse nur, wenn Google sie als bestätigt meldet. Gibt es die
#   Adresse schon, lehnt Authentik die Anmeldung ab (email_deny), der Mensch nimmt den
#   bisherigen Weg. Ohne bestätigte Adresse bleibt sie leer, und Authentik lehnt die
#   Anmeldung ebenfalls ab (leere Adresse bei email_deny, matcher.py). Dann bleibt der
#   Mail-Link.
# - Facebook ist weggelassen: Es liefert kein email_verified (claims_supported geprüft
#   09.12.2026), und ohne Adresse bekämen Eltern weder Quittungen noch Erinnerungen.
#   Microsoft ebenso (kein verlässliches email_verified), Apple wegen der Kosten. Eine
#   Quelle ohne verlässliche Bestätigung kommt nur mit eigener Bestätigung per Mail dazu.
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
    # Google meldet die Bestätigung je nach Endpunkt als email_verified (OIDC) oder
    # verified_email (ältere Userinfo). Nur ein echtes True zählt.
    bestaetigt = info.get("email_verified") is True or info.get("verified_email") is True
    adresse = (info.get("email") or "").strip()
    if adresse and bestaetigt:
        return {
            "username": adresse,
            "email": adresse,
            "attributes": {"email_verified_address": adresse},
        }
    # Nicht bestätigt: keine Adresse, Authentik lehnt die Anmeldung über Google ab.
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
  user_matching_mode  = "email_deny"
  property_mappings   = [authentik_property_mapping_source_oauth.runner-event-google.id]

  promoted = true
}
