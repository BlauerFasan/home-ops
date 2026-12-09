# Registrierung mit Name, Mailadresse und Passwort (Ergänzung 2.1c.b zu ADR 0009).
# Verlinkt als «Konto erstellen» auf der Login-Seite.
#
# Ablauf:
#   10 Angaben        Name, Mailadresse, Passwort zweimal, Passwort-Richtlinie
#   20 Konto anlegen  inaktiv und als unbestätigt markiert. Gibt es die Adresse schon,
#                     geht der Link an das bestehende Konto (verrät nichts, keine Doppel)
#   30 Mail-Link      Bestätigung der Adresse
#   40 Anmelden       erst jetzt aktiv, Adresse bestätigt
#
# Schutz vor vorab angelegten Konten: Ein Konto aus der Registrierung bleibt inaktiv,
# bis der Link aus der Mail geöffnet wurde. Das Passwort gilt erst ab diesem Moment,
# und zwar das aus demselben Ablauf wie der geöffnete Link.

resource "authentik_flow" "runner-event-registrierung" {
  name        = "runner-event Registrierung"
  title       = "Konto erstellen"
  slug        = "runner-event-registrierung"
  designation = "enrollment"

  authentication = "require_unauthenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

# --- 10 Angaben ---

resource "authentik_stage_prompt_field" "runner-event-registrierung-name" {
  name      = "runner-event-registrierung-name"
  field_key = "name"
  label     = "Vorname und Nachname"
  type      = "text"
  required  = true
  order     = 10
}

resource "authentik_stage_prompt_field" "runner-event-registrierung-email" {
  name      = "runner-event-registrierung-email"
  field_key = "email"
  label     = "Mailadresse"
  type      = "email"
  required  = true
  order     = 20
}

resource "authentik_stage_prompt_field" "runner-event-registrierung-passwort" {
  name      = "runner-event-registrierung-passwort"
  field_key = "password"
  label     = "Passwort"
  type      = "password"
  required  = true
  sub_text  = "Mindestens 12 Zeichen."
  order     = 30
}

resource "authentik_stage_prompt_field" "runner-event-registrierung-passwort-wiederholen" {
  name      = "runner-event-registrierung-passwort-wiederholen"
  field_key = "password_repeat"
  label     = "Passwort wiederholen"
  type      = "password"
  required  = true
  order     = 31
}

resource "authentik_stage_prompt" "runner-event-registrierung-angaben" {
  name = "runner-event-registrierung-angaben"
  fields = [
    authentik_stage_prompt_field.runner-event-registrierung-name.id,
    authentik_stage_prompt_field.runner-event-registrierung-email.id,
    authentik_stage_prompt_field.runner-event-registrierung-passwort.id,
    authentik_stage_prompt_field.runner-event-registrierung-passwort-wiederholen.id,
  ]
  validation_policies = [authentik_policy_password.runner-event-passwort-richtlinie.id]
}

resource "authentik_flow_stage_binding" "runner-event-registrierung-angaben" {
  target = authentik_flow.runner-event-registrierung.uuid
  stage  = authentik_stage_prompt.runner-event-registrierung-angaben.id
  order  = 10
}

# --- 20 Konto anlegen ---

# Gibt es die Adresse schon: kein neues Konto, der Link geht an das bestehende.
# Sonst: Benutzername = Mailadresse, Konto als unbestätigt markiert.
resource "authentik_policy_expression" "runner-event-registrierung-neue-adresse" {
  name       = "runner-event-registrierung-neue-adresse"
  expression = <<-EOT
    from authentik.core.models import User

    plan = request.context["flow_plan"]
    angaben = plan.context.get("prompt_data", {})
    adresse = (angaben.get("email") or "").strip()
    vorhanden = User.objects.filter(email__iexact=adresse).order_by("pk").first()
    if vorhanden:
        plan.context["pending_user"] = vorhanden
        return False
    angaben["email"] = adresse
    angaben["username"] = adresse
    angaben["attributes.runner_event_unbestaetigt"] = True
    return True
  EOT
}

resource "authentik_stage_user_write" "runner-event-registrierung-konto" {
  name                     = "runner-event-registrierung-konto"
  user_creation_mode       = "create_when_required"
  user_type                = "external"
  create_users_as_inactive = true
}

resource "authentik_flow_stage_binding" "runner-event-registrierung-konto" {
  target               = authentik_flow.runner-event-registrierung.uuid
  stage                = authentik_stage_user_write.runner-event-registrierung-konto.id
  order                = 20
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-registrierung-konto-neue-adresse" {
  target = local.policy_ziel["runner-event-registrierung-konto"]
  policy = authentik_policy_expression.runner-event-registrierung-neue-adresse.id
  order  = 0
}

# --- 30 Mail-Link ---

resource "authentik_stage_email" "runner-event-registrierung-bestaetigen" {
  name                = "runner-event-registrierung-bestaetigen"
  use_global_settings = true
  subject             = "Bitte bestätigen Sie Ihre Mailadresse"
  # Eigene Vorlage in ../mail-vorlagen/ (Text nennt die Gültigkeit von token_expiry)
  template     = "runner-event-registrierung.html"
  token_expiry = "minutes=30"
  # Aktiviert wird nur ein Konto aus der Registrierung, über die Richtlinie unten,
  # nie ein vom Admin gesperrtes.
  activate_user_on_success = false
  recovery_max_attempts    = 3
  recovery_cache_timeout   = "minutes=15"
}

resource "authentik_flow_stage_binding" "runner-event-registrierung-bestaetigen" {
  target = authentik_flow.runner-event-registrierung.uuid
  stage  = authentik_stage_email.runner-event-registrierung-bestaetigen.id
  order  = 30
}

# --- 40 Anmelden ---

resource "authentik_flow_stage_binding" "runner-event-registrierung-anmelden" {
  target               = authentik_flow.runner-event-registrierung.uuid
  stage                = authentik_stage_user_login.runner-event-anmelden.id
  order                = 40
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "runner-event-registrierung-anmelden-bestaetigt" {
  target = local.policy_ziel["runner-event-registrierung-anmelden"]
  policy = authentik_policy_expression.runner-event-bestaetigt-mit-passwort.id
  order  = 0
}

# --- Gemeinsam mit «Passwort vergessen» ---

# Nach einem geöffneten Mail-Link: Adresse gilt als bestätigt. Ein Konto aus der
# Registrierung wird erst jetzt aktiv und erhält das Passwort aus diesem Ablauf.
# Läuft immer durch (return True).
resource "authentik_policy_expression" "runner-event-bestaetigt-mit-passwort" {
  name = "runner-event-bestaetigt-mit-passwort"
  # Passwort über PasswordDevice: User.set_password gibt es seit Authentik 2026.x nicht mehr.
  expression = <<-EOT
    from authentik.stages.password.models import PasswordDevice

    user = request.context.get("pending_user")
    token = request.context.get("is_restored")
    if user and user.pk and user.email and token and token.user_id == user.pk:
        if user.attributes.get("runner_event_unbestaetigt"):
            passwort = (request.context.get("prompt_data") or {}).get("password")
            if passwort:
                PasswordDevice.set_password(user, passwort, signal=False)
            user.is_active = True
            user.attributes.pop("runner_event_unbestaetigt", None)
        user.attributes["email_verified_address"] = user.email
        user.save()
    return True
  EOT
}

resource "authentik_policy_password" "runner-event-passwort-richtlinie" {
  name           = "runner-event-passwort-richtlinie"
  password_field = "password"
  error_message  = "Das Passwort ist zu kurz, zu einfach oder schon in einem Datenleck aufgetaucht."

  check_static_rules = true
  length_min         = 12
  amount_uppercase   = 0
  amount_lowercase   = 0
  amount_digits      = 0
  amount_symbols     = 0

  check_have_i_been_pwned = true
  hibp_allowed_count      = 0

  check_zxcvbn           = true
  zxcvbn_score_threshold = 3
}
