# «Passwort vergessen» (Ergänzung 2.1c.b zu ADR 0009). Verlinkt auf der Login-Seite.
#
# Ablauf:
#   10 Identifikation  Mailadresse, verrät nicht, ob es ein Konto gibt
#   20 Mail-Link       an die gespeicherte Adresse, gedrosselt
#   25 Ende            nur für unbekannte Adressen
#   30 Neues Passwort  zweimal, Passwort-Richtlinie
#   40 Speichern
#   50 Anmelden        Adresse bestätigt. Ein noch unbestätigtes Konto aus der Registrierung
#                      wird damit aktiv, mit dem neuen Passwort (Schutz vor vorab angelegten Konten).

resource "authentik_flow" "runner-event-passwort-vergessen" {
  name        = "runner-event Passwort vergessen"
  title       = "Passwort vergessen"
  slug        = "runner-event-passwort-vergessen"
  designation = "recovery"

  authentication = "require_unauthenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_stage_identification" "runner-event-passwort-vergessen-identifikation" {
  name                      = "runner-event-passwort-vergessen-identifikation"
  user_fields               = ["email"]
  case_insensitive_matching = true
  pretend_user_exists       = true
  show_matched_user         = false
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-identifikation" {
  target = authentik_flow.runner-event-passwort-vergessen.uuid
  stage  = authentik_stage_identification.runner-event-passwort-vergessen-identifikation.id
  order  = 10
}

# Für eine unbekannte Adresse geht keine Mail weg (pretend_user_exists lässt den Flow trotzdem weiterlaufen).
resource "authentik_policy_expression" "runner-event-bestehendes-konto" {
  name       = "runner-event-bestehendes-konto"
  expression = <<-EOT
    user = request.context.get("pending_user")
    return bool(user and user.pk)
  EOT
}

resource "authentik_stage_email" "runner-event-passwort-vergessen-mail" {
  name                     = "runner-event-passwort-vergessen-mail"
  use_global_settings      = true
  subject                  = "Neues Passwort setzen"
  template                 = "email/password_reset.html"
  token_expiry             = "minutes=15"
  activate_user_on_success = false
  recovery_max_attempts    = 3
  recovery_cache_timeout   = "minutes=15"
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-mail" {
  target               = authentik_flow.runner-event-passwort-vergessen.uuid
  stage                = authentik_stage_email.runner-event-passwort-vergessen-mail.id
  order                = 20
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-passwort-vergessen-mail-bestehend" {
  target = authentik_flow_stage_binding.runner-event-passwort-vergessen-mail.id
  policy = authentik_policy_expression.runner-event-bestehendes-konto.id
  order  = 0
}

# Unbekannte Adresse: Ende mit derselben Auskunft wie bei einem Konto, kein Feld für ein Passwort.
# Die Seite unterscheidet sich trotzdem von der Seite «Mail verschickt»: Abnahme, ob das reicht.
resource "authentik_stage_deny" "runner-event-passwort-vergessen-ende" {
  name         = "runner-event-passwort-vergessen-ende"
  deny_message = "Falls es ein Konto mit dieser Adresse gibt, haben wir Ihnen eine Mail geschickt."
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-ende" {
  target               = authentik_flow.runner-event-passwort-vergessen.uuid
  stage                = authentik_stage_deny.runner-event-passwort-vergessen-ende.id
  order                = 25
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-passwort-vergessen-ende-unbekannt" {
  target = authentik_flow_stage_binding.runner-event-passwort-vergessen-ende.id
  policy = authentik_policy_expression.runner-event-bestehendes-konto.id
  negate = true
  order  = 0
}

resource "authentik_stage_prompt_field" "runner-event-neues-passwort" {
  name      = "runner-event-neues-passwort"
  field_key = "password"
  label     = "Neues Passwort"
  type      = "password"
  required  = true
  sub_text  = "Mindestens 12 Zeichen."
  order     = 10
}

resource "authentik_stage_prompt_field" "runner-event-neues-passwort-wiederholen" {
  name      = "runner-event-neues-passwort-wiederholen"
  field_key = "password_repeat"
  label     = "Neues Passwort wiederholen"
  type      = "password"
  required  = true
  order     = 11
}

resource "authentik_stage_prompt" "runner-event-neues-passwort" {
  name = "runner-event-neues-passwort"
  fields = [
    authentik_stage_prompt_field.runner-event-neues-passwort.id,
    authentik_stage_prompt_field.runner-event-neues-passwort-wiederholen.id,
  ]
  validation_policies = [authentik_policy_password.runner-event-passwort-richtlinie.id]
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-neues-passwort" {
  target = authentik_flow.runner-event-passwort-vergessen.uuid
  stage  = authentik_stage_prompt.runner-event-neues-passwort.id
  order  = 30
}

resource "authentik_stage_user_write" "runner-event-passwort-speichern" {
  name               = "runner-event-passwort-speichern"
  user_creation_mode = "never_create"
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-speichern" {
  target = authentik_flow.runner-event-passwort-vergessen.uuid
  stage  = authentik_stage_user_write.runner-event-passwort-speichern.id
  order  = 40
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-anmelden" {
  target               = authentik_flow.runner-event-passwort-vergessen.uuid
  stage                = authentik_stage_user_login.runner-event-anmelden.id
  order                = 50
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-passwort-vergessen-anmelden-bestaetigt" {
  target = authentik_flow_stage_binding.runner-event-passwort-vergessen-anmelden.id
  policy = authentik_policy_expression.runner-event-bestaetigt-mit-passwort.id
  order  = 0
}
