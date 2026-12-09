# Abmelden für runner-event (Entscheid 16 in runner-event, plan.md Block 2.1c.b).
#
# Die App beendet ihre eigene Sitzung (POST /api/v1/abmelden) und schickt den Browser danach
# an den end_session_endpoint der Anwendung:
#   https://auth.dsr.<domain>/application/o/runner-event/end-session/
# Ohne Parameter, ohne id_token_hint. Der Provider hat keine Redirect-URI vom Typ «logout»,
# deshalb ignoriert Authentik post_logout_redirect_uri und verlangt kein id_token_hint
# (authentik/providers/oauth2/views/end_session.py, 2026.11). Die App speichert kein ID-Token.
#
# Der Flow beendet die Sitzung bei Authentik und leitet fest auf die Startseite der App.
# Ohne Sitzung (schon abgelaufen) läuft er trotzdem durch und leitet ebenfalls weiter.
# Bewusst in Kauf genommen: Jede Seite kann den Browser auf diese Adresse schicken und so
# abmelden (Logout-CSRF). Folge ist nur ein erneuter Login.

resource "authentik_flow" "runner-event-abmelden" {
  name        = "runner-event Abmelden"
  title       = "Abmelden"
  slug        = "runner-event-abmelden"
  designation = "invalidation"

  authentication = "none"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_stage_user_logout" "runner-event-abmelden" {
  name = "runner-event-abmelden"
}

resource "authentik_flow_stage_binding" "runner-event-abmelden-abmelden" {
  target = authentik_flow.runner-event-abmelden.uuid
  stage  = authentik_stage_user_logout.runner-event-abmelden.id
  order  = 10
}

resource "authentik_stage_redirect" "runner-event-zur-app" {
  name          = "runner-event-zur-app"
  mode          = "static"
  target_static = data.sops_file.secrets.data["runner-event_endpoint"]
  keep_context  = false
}

resource "authentik_flow_stage_binding" "runner-event-abmelden-zur-app" {
  target = authentik_flow.runner-event-abmelden.uuid
  stage  = authentik_stage_redirect.runner-event-zur-app.id
  order  = 20
}
