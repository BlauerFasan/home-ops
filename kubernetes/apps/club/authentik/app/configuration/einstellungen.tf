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
}
