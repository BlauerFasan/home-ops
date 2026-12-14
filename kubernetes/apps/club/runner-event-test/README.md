# runner-event

Webapp für «Dä Schnällscht Rorschacher». Code und Image: privates Repo `BlauerFasan/runner-event`, Image `ghcr.io/blauerfasan/runner-event`.

## Ablauf beim Start

1. `init-db` (postgres-init): legt Datenbank und eigenen Benutzer im Cluster `home-ops18` an. Nur dieser Container sieht den Superuser (`runner-event-init-db`).
2. `migrate`: dasselbe Image wie die App, `server migrate`. Schlägt die Migration fehl, startet die neue Version nicht.
3. `app`: Liveness `/healthz`, Readiness `/readyz`.

`migrate` und `app` bekommen nur `DATABASE_URL` des eigenen Benutzers (`runner-event-secret`).

## Secrets (`app/secrets.sops.yaml`)

| Secret | Inhalt | Verwendet von |
| --- | --- | --- |
| `runner-event-init-db` | `INIT_POSTGRES_*` inkl. Superuser | nur `init-db` |
| `runner-event-secret` | `DATABASE_URL` (eigener Benutzer, `sslmode=require`) | `migrate`, `app` |
| `blauerfasan-ghcr-auth` | Pull-Secret ghcr, PAT nur `read:packages` | nur `imagePullSecrets` |

## Hostname

Pro Umgebung in `ks.yaml` (`GATUS_SUBDOMAIN`, `GATUS_DOMAIN`). HTTPRoute und externer Gatus-Check (`/readyz`) verwenden denselben Wert. Ein Wechsel braucht keine Codeänderung. Ab dem Login gehört die OIDC-Redirect-URI zur Wechsel-Checkliste.
