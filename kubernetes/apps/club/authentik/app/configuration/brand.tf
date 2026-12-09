# Aussehen nach ADR 0006 und docs/design/skizze.html (Abschnitt «Login») von runner-event.
# Die Dateien liegen in ../branding/ und kommen als ConfigMap nach /web/dist/custom
# in den Server-Pod (kustomization.yaml, helmrelease.yaml). Authentik liefert sie selbst
# unter /static/dist/custom/ aus, nichts kommt von fremden Servern (auch keine Schrift).

locals {
  branding = "/static/dist/custom"
  # Neuer Dateiname bei jeder Änderung: Browser halten /static/ lange im Cache.
  flow_background = "${local.branding}/hintergrund-2.svg"
  # Karte rechts, Hintergrund mit Logo links wie in der Skizze. Am Handy nur die Karte.
  flow_layout = "content_right"
  # https://auth.dsr.<domain>/ → auth.dsr.<domain>
  authentik_domain = trimsuffix(trimprefix(trimprefix(data.sops_file.secrets.data["authentik_endpoint"], "https://"), "http://"), "/")
}

resource "authentik_brand" "runner-event" {
  domain  = local.authentik_domain
  default = false

  branding_title                   = "Dä Schnällscht Rorschacher"
  branding_logo                    = "${local.branding}/logo.svg"
  branding_favicon                 = "${local.branding}/favicon.ico"
  branding_default_flow_background = local.flow_background
  branding_custom_css              = file("${path.module}/branding.css")

  # Externe Benutzer (alle Konten der App) landen nach der Anmeldung in der App statt auf
  # /if/user/, die nur interne Benutzer öffnen dürfen («Erlaubnis verweigert»).
  default_application = authentik_application.runner-event-app.uuid

  # Auch wer Authentik direkt aufruft, landet in diesen Flows.
  flow_authentication = authentik_flow.runner-event-login.uuid
  flow_recovery       = authentik_flow.runner-event-passwort-vergessen.uuid
  flow_invalidation   = data.authentik_flow.default-invalidation-flow.id
  # Kein flow_user_settings: Mailadresse und Benutzername bleiben unveränderbar
  # (Prüfliste 2.1c.b, Entscheid 20). Wird mit Schritt 4 entschieden.

  attributes = jsonencode({
    settings = {
      locale = "de"
      # Nicht dokumentiert, Abnahme: helles Erscheinungsbild auch bei dunklem System.
      theme = { base = "light" }
    }
  })
}
