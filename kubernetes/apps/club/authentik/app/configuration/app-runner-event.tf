# Anwendung «Dä Schnällscht Rorschacher» (runner-event)
# Werte: README von runner-event, Abschnitt «Login über Authentik», Prüfliste in plan.md (Block 2.1c.b)
#
# Keine Bindung an eine Gruppe: Jede Person mit Konto darf sich anmelden,
# die Rechte pro Event prüft die App.

data "authentik_property_mapping_provider_scope" "oidc-scopes-runner-event" {
  # Nur openid und profile aus den Standard-Zuordnungen. Für email gilt die
  # eigene Zuordnung unten, die Standard-Zuordnung für email nicht zusätzlich zuweisen.
  managed_list = [
    "goauthentik.io/providers/oauth2/scope-openid",
    "goauthentik.io/providers/oauth2/scope-profile"
  ]
}

resource "authentik_property_mapping_provider_scope" "runner-event-scope-email" {
  name        = "runner-event: email mit bestätigter Adresse"
  scope_name  = "email"
  description = "Mailadresse. email_verified nur, wenn genau diese Adresse bestätigt ist."
  # Die Bestätigung hängt an der Adresse selbst, nicht an einem Ja oder Nein am Konto:
  # Die Flows (Mail-Link, später Quellen mit verlässlichem Claim) schreiben die
  # bestätigte Adresse in das Attribut email_verified_address (login-flow.tf).
  # Ändert sich die Adresse, ist email_verified false, bis die neue Adresse
  # selbst bestätigt ist.
  expression = <<-EOT
    adresse = request.user.email or ""
    bestaetigt = request.user.attributes.get("email_verified_address", "")
    return {
        "email": adresse,
        "email_verified": adresse != "" and adresse == bestaetigt,
    }
  EOT
}

resource "authentik_provider_oauth2" "runner-event-provider" {
  name          = "runner-event"
  client_type   = "confidential"
  client_id     = data.sops_file.secrets.data["runner-event_client-id"]
  client_secret = data.sops_file.secrets.data["runner-event_client-secret"]
  allowed_redirect_uris = [
    {
      matching_mode     = "strict",
      redirect_uri_type = "authorization",
      url               = data.sops_file.secrets.data["runner-event_redirect-url"],
    },
    # Lokal mit make dev (optional, nur für die Abnahme von 2.1c.c):
    {
      matching_mode     = "strict",
      redirect_uri_type = "authorization",
      url               = "http://localhost:8080/api/v1/login/callback",
    },
  ]

  grant_types = ["authorization_code"]

  # RS256 mit dem Schlüssel von Authentik. Ohne signing_key signiert Authentik
  # mit dem Client-Secret (HS256), das nimmt die App nicht an.
  signing_key = data.authentik_certificate_key_pair.default.id

  # Feste Kennung des Benutzers, nie Mailadresse oder Benutzername.
  # ADMIN_SUBJECTS in der App enthält genau diese Kennungen.
  sub_mode = "hashed_user_id"

  authorization_flow = data.authentik_flow.default-provider-authorization-implicit-consent.id
  # Beendet auch die Sitzung bei Authentik und leitet zur App (abmelden-flow.tf, Entscheid 16).
  invalidation_flow = authentik_flow.runner-event-abmelden.uuid
  # Flow nach ADR 0009: Mail-Link ohne Passwort, später die Quellen (login-flow.tf).
  authentication_flow = authentik_flow.runner-event-login.uuid

  property_mappings = concat(
    data.authentik_property_mapping_provider_scope.oidc-scopes-runner-event.ids,
    [authentik_property_mapping_provider_scope.runner-event-scope-email.id],
  )
  include_claims_in_id_token = true

  access_code_validity  = "minutes=1"
  access_token_validity = "minutes=10"
  # Die App fragt kein offline_access an und nutzt keine Refresh-Tokens.
  refresh_token_validity = "minutes=10"
  issuer_mode            = "per_provider"
}

resource "authentik_application" "runner-event-app" {
  name              = "Dä Schnällscht Rorschacher"
  slug              = "runner-event"
  protocol_provider = authentik_provider_oauth2.runner-event-provider.id
  open_in_new_tab   = false
  meta_launch_url   = data.sops_file.secrets.data["runner-event_endpoint"]
}

# Jede Person mit Konto darf sich anmelden, die Rechte prüft die App (Prüfliste 2.1c.b).
# Ausdrücklich gebunden, weil core_default_app_access aus bleibt (einstellungen.tf): Ohne
# Bindung wäre die Anwendung für niemanden zugänglich, auch nicht für Admins.
resource "authentik_policy_expression" "runner-event-zugriff" {
  name       = "runner-event-zugriff"
  expression = "return True"
}

resource "authentik_policy_binding" "runner-event-zugriff" {
  target = authentik_application.runner-event-app.uuid
  policy = authentik_policy_expression.runner-event-zugriff.id
  order  = 0
}
