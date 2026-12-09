# Systemweite Einstellungen der Instanz.
#
# Mailadresse und Benutzername dürfen Benutzer nicht selbst ändern: Die App
# löst Einladungen über die Mailadresse ein (Entscheid 20 in runner-event).
# Die Brand bindet zwar keinen flow_user_settings, der Standard-Flow
# default-user-settings-flow lässt sich aber direkt unter /if/flow/… öffnen.
# Seine Prompt-Richtlinie liest diese Werte. Sie sind die Standardwerte von
# authentik, hier ausdrücklich gesetzt, damit niemand sie in der Oberfläche
# unbemerkt umstellt.
resource "authentik_system_settings" "einstellungen" {
  default_user_change_email    = false
  default_user_change_username = false
  default_user_change_name     = true

  # Ausdrücklich gesetzt: Ohne Angabe schreibt der Provider seinen Standard (alles false),
  # auch über Werte, die in der Oberfläche gesetzt wurden.
  # core_default_app_access aus: Eine Anwendung ohne Bindung ist für niemanden offen.
  # runner-event erlaubt den Zugriff über eine eigene Bindung (app-runner-event.tf).
  flags = jsonencode({
    core_default_app_access                = false
    enterprise_audit_include_expanded_diff = false
    flows_continuous_login                 = false
    rbac_custom_permissions                = false
  })
}
