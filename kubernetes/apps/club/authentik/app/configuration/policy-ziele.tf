# Ziele für Richtlinien an Stage-Bindings.
#
# Eine Policy-Binding auf eine Stage-Binding braucht als target deren policybindingmodel_ptr_id.
# Der Provider liefert als id aber die fsb_uuid und bietet das andere Feld nicht an
# (Fehler «Invalid pk … object does not exist»). Deshalb wird es hier über die API gelesen.
# Gelesen wird erst, wenn die Stage-Binding existiert, also im selben apply.

locals {
  # Name der Stage-Binding → ihre fsb_uuid
  stage_bindings_mit_richtlinie = {
    runner-event-login-passwort              = authentik_flow_stage_binding.runner-event-login-passwort.id
    runner-event-login-name                  = authentik_flow_stage_binding.runner-event-login-name.id
    runner-event-login-konto-anlegen         = authentik_flow_stage_binding.runner-event-login-konto-anlegen.id
    runner-event-login-mail-link             = authentik_flow_stage_binding.runner-event-login-mail-link.id
    runner-event-login-anmelden              = authentik_flow_stage_binding.runner-event-login-anmelden.id
    runner-event-passwort-vergessen-anmelden = authentik_flow_stage_binding.runner-event-passwort-vergessen-anmelden.id
    runner-event-registrierung-konto         = authentik_flow_stage_binding.runner-event-registrierung-konto.id
    runner-event-registrierung-anmelden      = authentik_flow_stage_binding.runner-event-registrierung-anmelden.id

    # zweiter-faktor.tf
    runner-event-login-zweiter-faktor                = authentik_flow_stage_binding.runner-event-login-zweiter-faktor.id
    runner-event-registrierung-zweiter-faktor        = authentik_flow_stage_binding.runner-event-registrierung-zweiter-faktor.id
    runner-event-passwort-vergessen-zweiter-faktor   = authentik_flow_stage_binding.runner-event-passwort-vergessen-zweiter-faktor.id
    runner-event-quelle-anmelden-zweiter-faktor      = authentik_flow_stage_binding.runner-event-quelle-anmelden-zweiter-faktor.id
    runner-event-quelle-registrierung-zweiter-faktor = authentik_flow_stage_binding.runner-event-quelle-registrierung-zweiter-faktor.id
  }

  # Flows von Authentik, an die eine Richtlinie direkt gebunden wird (Slug).
  # Auch hier braucht target die policybindingmodel_ptr_id, nicht die uuid des Flows.
  flows_mit_richtlinie = toset(["default-authentication-flow"])

  # Name der Stage-Binding → Ziel für authentik_policy_binding.target
  policy_ziel = {
    for name, antwort in data.http.stage_binding : name => jsondecode(antwort.response_body).policybindingmodel_ptr_id
  }

  # Slug des Flows → Ziel für authentik_policy_binding.target
  flow_policy_ziel = {
    for slug, antwort in data.http.flow : slug => jsondecode(antwort.response_body).policybindingmodel_ptr_id
  }
}

data "http" "stage_binding" {
  for_each = local.stage_bindings_mit_richtlinie

  url = "${trimsuffix(data.sops_file.secrets.data["authentik_endpoint"], "/")}/api/v3/flows/bindings/${each.value}/"
  request_headers = {
    Accept        = "application/json"
    Authorization = "Bearer ${data.sops_file.secrets.data["authentik_token"]}"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Stage-Binding ${each.key} nicht lesbar (HTTP ${self.status_code})."
    }
  }
}

data "http" "flow" {
  for_each = local.flows_mit_richtlinie

  url = "${trimsuffix(data.sops_file.secrets.data["authentik_endpoint"], "/")}/api/v3/flows/instances/${each.value}/"
  request_headers = {
    Accept        = "application/json"
    Authorization = "Bearer ${data.sops_file.secrets.data["authentik_token"]}"
  }

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Flow ${each.key} nicht lesbar (HTTP ${self.status_code})."
    }
  }
}
