# Login für runner-event nach ADR 0009 mit Ergänzung 2.1c.b: Mail-Link ohne Passwort,
# Passwort für Konten aus der Registrierung (registrierung-flow.tf), später die sozialen Quellen.
# Kein Benutzername. Neue Konten ohne Passwort entstehen beim ersten Mail-Link.
# Vorlage: Beispiel-Flow «flows-login-email-magic-link» und «Verify email addresses»
# in der Doku von Authentik 2026.11.
#
# Ablauf:
#   10 Identifikation  Mailadresse (später auch die Quellen), Links «Konto erstellen»
#                      und «Passwort vergessen»
#   15 Passwort        nur für bestehende Konten mit Passwort
#   20 Name            nur für neue Konten
#   30 Konto anlegen   nur für neue Konten
#   40 Mail-Link       für alle ohne Passwort, an die gespeicherte Adresse
#   50 Anmelden        Sitzung 36 Stunden, nach einem Mail-Link gilt die Adresse als bestätigt

resource "authentik_flow" "runner-event-login" {
  name        = "runner-event Login"
  title       = "Anmelden"
  slug        = "runner-event-login"
  designation = "authentication"

  authentication = "require_unauthenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

# --- 10 Identifikation ---

resource "authentik_stage_identification" "runner-event-identifikation" {
  name        = "runner-event-identifikation"
  user_fields = ["email"]
  # Soziale Quellen als Knöpfe (quellen.tf). Apple und Microsoft folgen.
  sources = [
    authentik_source_oauth.google.uuid,
    authentik_source_oauth.facebook.uuid,
  ]
  show_source_labels = true

  case_insensitive_matching = true
  # Unbekannte Adressen laufen weiter (neues Konto), ohne zu verraten, ob es ein Konto gibt.
  pretend_user_exists = true
  show_matched_user   = false
  enable_remember_me  = false

  enrollment_flow = authentik_flow.runner-event-registrierung.uuid
  recovery_flow   = authentik_flow.runner-event-passwort-vergessen.uuid
}

resource "authentik_flow_stage_binding" "runner-event-login-identifikation" {
  target = authentik_flow.runner-event-login.uuid
  stage  = authentik_stage_identification.runner-event-identifikation.id
  order  = 10
}

# --- 15 Passwort, nur für bestehende Konten mit Passwort ---

resource "authentik_policy_expression" "runner-event-hat-passwort" {
  name = "runner-event-hat-passwort"
  # Konten aus dem Mail-Link haben kein Passwort. Seit Authentik 2026.x liegt das
  # Passwort in einem eigenen PasswordDevice. Ohne Gerät oder mit unbrauchbarem
  # Hash (beginnt mit «!») gilt das Konto als ohne Passwort.
  expression = <<-EOT
    from authentik.stages.password.models import PasswordDevice

    user = request.context.get("pending_user")
    if not (user and user.pk):
        return False
    geraet = PasswordDevice.objects.filter(user=user).first()
    return bool(geraet and geraet.password and not geraet.password.startswith("!"))
  EOT
}

resource "authentik_stage_password" "runner-event-passwort" {
  name                          = "runner-event-passwort"
  backends                      = ["authentik.core.auth.InbuiltBackend"]
  allow_show_password           = true
  failed_attempts_before_cancel = 5
}

resource "authentik_flow_stage_binding" "runner-event-login-passwort" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_password.runner-event-passwort.id
  order                = 15
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-login-passwort-hat-passwort" {
  target = local.policy_ziel["runner-event-login-passwort"]
  policy = authentik_policy_expression.runner-event-hat-passwort.id
  order  = 0
}

# --- 20 und 30 nur für neue Konten ---

resource "authentik_policy_expression" "runner-event-neues-konto" {
  name       = "runner-event-neues-konto"
  expression = <<-EOT
    pending_user = request.context.get("pending_user")
    return not pending_user or pending_user.pk is None
  EOT
}

resource "authentik_stage_prompt_field" "runner-event-name" {
  name      = "runner-event-name"
  field_key = "name"
  label     = "Vorname und Nachname"
  type      = "text"
  required  = true
  order     = 10
}

resource "authentik_stage_prompt_field" "runner-event-email" {
  name                     = "runner-event-email"
  field_key                = "email"
  label                    = "Mailadresse"
  type                     = "hidden"
  required                 = true
  initial_value_expression = true
  initial_value            = <<-EOT
    try:
        return user.email
    except Exception:
        return ""
  EOT
  order                    = 20
}

resource "authentik_stage_prompt_field" "runner-event-username" {
  name                     = "runner-event-username"
  field_key                = "username"
  label                    = "Benutzername"
  type                     = "hidden"
  required                 = true
  initial_value_expression = true
  initial_value            = <<-EOT
    try:
        return user.email
    except Exception:
        return ""
  EOT
  order                    = 30
}

resource "authentik_stage_prompt" "runner-event-neues-konto" {
  name = "runner-event-neues-konto"
  fields = [
    authentik_stage_prompt_field.runner-event-name.id,
    authentik_stage_prompt_field.runner-event-email.id,
    authentik_stage_prompt_field.runner-event-username.id,
  ]
}

resource "authentik_flow_stage_binding" "runner-event-login-name" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_prompt.runner-event-neues-konto.id
  order                = 20
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-login-name-neu" {
  target = local.policy_ziel["runner-event-login-name"]
  policy = authentik_policy_expression.runner-event-neues-konto.id
  order  = 0
}

resource "authentik_stage_user_write" "runner-event-konto-anlegen" {
  name               = "runner-event-konto-anlegen"
  user_creation_mode = "create_when_required"
  user_type          = "external"
  # Aktiv angelegt: Ohne Mail-Link kommt niemand in ein solches Konto, und
  # activate_user_on_success bleibt aus, damit ein Mail-Link nie ein vom Admin
  # gesperrtes Konto wieder aktiviert.
  create_users_as_inactive = false
}

resource "authentik_flow_stage_binding" "runner-event-login-konto-anlegen" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_user_write.runner-event-konto-anlegen.id
  order                = 30
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

# Wie runner-event-neues-konto, entfernt aber den vorläufigen Benutzer aus der Identifikation
# (pretend_user_exists, ungespeichert, Typ internal). Sonst speichert «Konto anlegen» genau
# diesen Benutzer als internes Konto statt ein neues mit user_type external anzulegen.
# Mailadresse und Benutzername kommen aus prompt_data.
resource "authentik_policy_expression" "runner-event-neues-konto-anlegen" {
  name       = "runner-event-neues-konto-anlegen"
  expression = <<-EOT
    plan = request.context["flow_plan"]
    pending_user = plan.context.get("pending_user")
    if pending_user is not None and pending_user.pk is not None:
        return False
    plan.context.pop("pending_user", None)
    return True
  EOT
}

resource "authentik_policy_binding" "runner-event-login-konto-anlegen-neu" {
  target = local.policy_ziel["runner-event-login-konto-anlegen"]
  policy = authentik_policy_expression.runner-event-neues-konto-anlegen.id
  order  = 0
}

# --- 40 Mail-Link ---

resource "authentik_stage_email" "runner-event-mail-link" {
  name                = "runner-event-mail-link"
  use_global_settings = true
  subject             = "Ihr Link zur Anmeldung"
  # Eigene Vorlage in ../mail-vorlagen/ (Text nennt die Gültigkeit von token_expiry)
  template                 = "runner-event-mail-link.html"
  token_expiry             = "minutes=15"
  activate_user_on_success = false
  # Drosselung des Versands. Ob sie auch im Login greift, sagt die Doku nicht: Abnahme.
  recovery_max_attempts  = 3
  recovery_cache_timeout = "minutes=15"
}

resource "authentik_flow_stage_binding" "runner-event-login-mail-link" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_email.runner-event-mail-link.id
  order                = 40
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

# Wer ein Passwort hat, meldet sich mit dem Passwort an. Vergessen: «Passwort vergessen».
resource "authentik_policy_binding" "runner-event-login-mail-link-ohne-passwort" {
  target = local.policy_ziel["runner-event-login-mail-link"]
  policy = authentik_policy_expression.runner-event-hat-passwort.id
  negate = true
  order  = 0
}

# --- 50 Anmelden ---

resource "authentik_stage_user_login" "runner-event-anmelden" {
  name = "runner-event-anmelden"
  # Höchstens 36 Stunden, kein «angemeldet bleiben» (Entscheid 16, ADR 0009).
  session_duration   = "hours=36"
  remember_me_offset = "seconds=0"
}

resource "authentik_flow_stage_binding" "runner-event-login-anmelden" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_user_login.runner-event-anmelden.id
  order                = 50
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

# Merkt die Adresse, an die der Mail-Link ging, als bestätigt (Doku «Verify email addresses»).
# Nach einer Anmeldung mit Passwort gibt es kein is_restored, die Adresse bleibt wie sie ist.
# Die Zuordnung für den Scope email vergleicht sie mit der aktuellen Adresse.
# Läuft immer durch (return True), sperrt also nie den Login.
resource "authentik_policy_expression" "runner-event-adresse-bestaetigt" {
  name       = "runner-event-adresse-bestaetigt"
  expression = <<-EOT
    user = request.context.get("pending_user")
    token = request.context.get("is_restored")
    if user and user.pk and user.email and token and token.user_id == user.pk:
        user.attributes["email_verified_address"] = user.email
        user.save(update_fields=["attributes"])
    return True
  EOT
}

resource "authentik_policy_binding" "runner-event-login-anmelden-bestaetigt" {
  target = local.policy_ziel["runner-event-login-anmelden"]
  policy = authentik_policy_expression.runner-event-adresse-bestaetigt.id
  order  = 0
}
