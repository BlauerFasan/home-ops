# Zweiter Faktor (Entscheid 21 in runner-event, plan.md Block 2.1c.b).
#
# Pflicht für:
# - alle Mitglieder der Gruppe zweiter-faktor-pflicht (Admins der App, ADMIN_SUBJECTS),
# - alle Admins von Authentik (Gruppe mit is_superuser), ohne eigene Pflege.
# Angeboten für alle anderen (OK): Wer freiwillig einen Faktor einrichtet, wird danach bei
# jedem Login danach gefragt. Einrichten über die Flows unten, Link an das OK:
#   https://auth.dsr.<domain>/if/flow/runner-event-totp-einrichten/
#   https://auth.dsr.<domain>/if/flow/runner-event-passkey-einrichten/
#
# Durchgesetzt in jedem Flow, der anmeldet: Login (Passwort und Mail-Link), Registrierung
# (meldet bei vergebener Adresse am bestehenden Konto an), «Passwort vergessen», Quellen.
# Der Standard-Flow default-authentication-flow ist gesperrt, sonst wäre er ein Login mit
# Passwort ohne zweiten Faktor.
#
# CHECKLISTE bei jeder Änderung an ADMIN_SUBJECTS in runner-event (ADR 0023):
# Jede Kennung (sub) in ADMIN_SUBJECTS gehört einem Konto in zweiter-faktor-pflicht.
# Gruppe und Variable sind zwei getrennte Listen. Ein sub in der Variable ohne Konto in der
# Gruppe wäre Admin ohne zweiten Faktor. Mitglieder pflegt der Mensch in der Oberfläche,
# Terraform verwaltet sie nicht.
#
# Kommt jemand nicht mehr hinein (Gerät verloren): Gerät in der Admin-Oberfläche löschen,
# beim nächsten Login richtet die Person einen neuen Faktor ein. Notfall ohne Admin-Zugang:
#   kubectl exec … -- ak create_recovery_key 1 <benutzername>

resource "authentik_group" "zweiter-faktor-pflicht" {
  name = "zweiter-faktor-pflicht"
  # users bewusst nicht gesetzt: Mitglieder pflegt der Mensch.
  lifecycle {
    ignore_changes = [users]
  }
}

# --- Faktoren ---

resource "authentik_stage_authenticator_totp" "runner-event-totp" {
  name           = "runner-event-totp"
  friendly_name  = "Authenticator-App"
  digits         = 6
  configure_flow = authentik_flow.runner-event-totp-einrichten.uuid
}

resource "authentik_stage_authenticator_webauthn" "runner-event-passkey" {
  name                     = "runner-event-passkey"
  friendly_name            = "Passkey oder Sicherheitsschlüssel"
  user_verification        = "preferred"
  resident_key_requirement = "preferred"
  configure_flow           = authentik_flow.runner-event-passkey-einrichten.uuid
}

# Fragt einen eingerichteten Faktor ab. Hat jemand mit Pflicht noch keinen, wählt er einen
# und richtet ihn sofort ein. Bei jedem Login, kein Merken des Geräts.
resource "authentik_stage_authenticator_validate" "runner-event-zweiter-faktor" {
  name                       = "runner-event-zweiter-faktor"
  device_classes             = ["totp", "webauthn"]
  not_configured_action      = "configure"
  configuration_stages       = [authentik_stage_authenticator_totp.runner-event-totp.id, authentik_stage_authenticator_webauthn.runner-event-passkey.id]
  last_auth_threshold        = "seconds=0"
  webauthn_user_verification = "preferred"
}

# Wann die Stage läuft. Nur bestehende Konten: Ein neues Konto ist in keiner Gruppe und hat
# keinen Faktor.
resource "authentik_policy_expression" "runner-event-zweiter-faktor-noetig" {
  name       = "runner-event-zweiter-faktor-noetig"
  expression = <<-EOT
    user = request.context.get("pending_user")
    if not (user and user.pk):
        return False
    if user.is_superuser or ak_is_group_member(user, name="${authentik_group.zweiter-faktor-pflicht.name}"):
        return True
    # Freiwillig eingerichtet (OK): dann auch abfragen.
    return ak_user_has_authenticator(user, "totp") or ak_user_has_authenticator(user, "webauthn")
  EOT
}

# --- In jedem Flow vor dem Anmelden ---

resource "authentik_flow_stage_binding" "runner-event-login-zweiter-faktor" {
  target               = authentik_flow.runner-event-login.uuid
  stage                = authentik_stage_authenticator_validate.runner-event-zweiter-faktor.id
  order                = 45
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_flow_stage_binding" "runner-event-registrierung-zweiter-faktor" {
  target               = authentik_flow.runner-event-registrierung.uuid
  stage                = authentik_stage_authenticator_validate.runner-event-zweiter-faktor.id
  order                = 35
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_flow_stage_binding" "runner-event-passwort-vergessen-zweiter-faktor" {
  target               = authentik_flow.runner-event-passwort-vergessen.uuid
  stage                = authentik_stage_authenticator_validate.runner-event-zweiter-faktor.id
  order                = 45
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_flow_stage_binding" "runner-event-quelle-anmelden-zweiter-faktor" {
  target               = authentik_flow.runner-event-quelle-anmelden.uuid
  stage                = authentik_stage_authenticator_validate.runner-event-zweiter-faktor.id
  order                = 5
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_flow_stage_binding" "runner-event-quelle-registrierung-zweiter-faktor" {
  target               = authentik_flow.runner-event-quelle-registrierung.uuid
  stage                = authentik_stage_authenticator_validate.runner-event-zweiter-faktor.id
  order                = 15
  evaluate_on_plan     = false
  re_evaluate_policies = true
}

resource "authentik_policy_binding" "zweiter-faktor-noetig" {
  for_each = toset([
    "runner-event-login-zweiter-faktor",
    "runner-event-registrierung-zweiter-faktor",
    "runner-event-passwort-vergessen-zweiter-faktor",
    "runner-event-quelle-anmelden-zweiter-faktor",
    "runner-event-quelle-registrierung-zweiter-faktor",
  ])

  target = local.policy_ziel[each.key]
  policy = authentik_policy_expression.runner-event-zweiter-faktor-noetig.id
  order  = 0
}

# --- Einrichten auf Wunsch (OK) ---

resource "authentik_flow" "runner-event-totp-einrichten" {
  name        = "runner-event Authenticator-App einrichten"
  title       = "Authenticator-App einrichten"
  slug        = "runner-event-totp-einrichten"
  designation = "stage_configuration"

  authentication = "require_authenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_flow_stage_binding" "runner-event-totp-einrichten" {
  target = authentik_flow.runner-event-totp-einrichten.uuid
  stage  = authentik_stage_authenticator_totp.runner-event-totp.id
  order  = 10
}

resource "authentik_flow" "runner-event-passkey-einrichten" {
  name        = "runner-event Passkey einrichten"
  title       = "Passkey oder Sicherheitsschlüssel einrichten"
  slug        = "runner-event-passkey-einrichten"
  designation = "stage_configuration"

  authentication = "require_authenticated"
  layout         = local.flow_layout
  background     = local.flow_background
}

resource "authentik_flow_stage_binding" "runner-event-passkey-einrichten" {
  target = authentik_flow.runner-event-passkey-einrichten.uuid
  stage  = authentik_stage_authenticator_webauthn.runner-event-passkey.id
  order  = 10
}

# --- Standard-Login von Authentik sperren ---

# default-authentication-flow ist unter /if/flow/default-authentication-flow/ erreichbar
# (geprüft 09.12.2026) und meldet mit Passwort an, ohne die Stage oben. Authentik legt ihn
# per Blueprint immer wieder an, deshalb sperren statt löschen.
resource "authentik_policy_expression" "gesperrt" {
  name       = "gesperrt"
  expression = "return False"
}

resource "authentik_policy_binding" "default-authentication-flow-gesperrt" {
  target = local.flow_policy_ziel["default-authentication-flow"]
  policy = authentik_policy_expression.gesperrt.id
  order  = 0
}
