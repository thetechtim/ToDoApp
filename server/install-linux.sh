#!/usr/bin/env bash
set -Eeuo pipefail

REPO_URL="https://github.com/supabase/supabase.git"
APP_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
MIGRATION="$APP_ROOT/supabase/migrations/202612010001_initial_schema.sql"
BACKUP_SCRIPT="$APP_ROOT/supabase/backup.sh"

fail() {
  printf 'Fehler: %s\n' "$1" >&2
  exit 1
}

for command in git docker openssl sed grep sort; do
  command -v "$command" >/dev/null 2>&1 || fail "'$command' fehlt. Installiere Docker Engine + Compose, Git und OpenSSL."
done
docker compose version >/dev/null 2>&1 || fail "Docker Compose v2 ist nicht verfügbar."
docker info >/dev/null 2>&1 || fail "Docker läuft nicht oder dein Benutzer darf Docker nicht verwenden."
[[ -f "$MIGRATION" ]] || fail "ToDoApp-Migration nicht gefunden: $MIGRATION"

default_dir="$HOME/todoapp-supabase"
read -r -p "Installationsordner [$default_dir]: " install_dir
install_dir="${install_dir:-$default_dir}"
[[ ! -e "$install_dir" ]] || fail "Zielordner existiert bereits: $install_dir. Wähle einen neuen Ordner."

read -r -p "VPN-IP, an die die API gebunden wird [127.0.0.1]: " api_bind_ip
api_bind_ip="${api_bind_ip:-127.0.0.1}"
[[ "$api_bind_ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || fail "Bitte eine IPv4-Adresse angeben."

read -r -p "Supabase-URL für die Geräte [https://todo.example.com]: " public_url
public_url="${public_url:-https://todo.example.com}"
[[ "$public_url" =~ ^https?://[^/[:space:]]+ ]] || fail "Die URL muss mit http:// oder https:// beginnen."

tmp_dir="$(mktemp -d)"
cleanup() { rm -rf -- "$tmp_dir"; }
trap cleanup EXIT

supabase_ref="${SUPABASE_REF:-}"
if [[ -z "$supabase_ref" ]]; then
  supabase_ref="$(git ls-remote --tags --refs "$REPO_URL" 'refs/tags/self-hosted/v*' \
    | sed 's#.*refs/tags/##' | sort -V | tail -n 1)"
fi
clone_args=(--depth 1 --filter=blob:none --sparse)
if [[ -n "$supabase_ref" ]]; then
  clone_args+=(--branch "$supabase_ref")
else
  supabase_ref="master"
fi

printf 'Lade offizielle Supabase-Docker-Vorlage (%s) …\n' "$supabase_ref"
git -c core.autocrlf=false clone "${clone_args[@]}" "$REPO_URL" "$tmp_dir/source"
git -C "$tmp_dir/source" config core.autocrlf false
git -C "$tmp_dir/source" sparse-checkout set docker
mkdir -p -- "$install_dir"
cp -a "$tmp_dir/source/docker/." "$install_dir/"
cd -- "$install_dir"
cp .env.example .env

set_env() {
  local key="$1" value="$2" escaped
  escaped="$(printf '%s' "$value" | sed 's/[\\&|]/\\&/g')"
  if grep -q "^${key}=" .env; then
    sed -i "s|^${key}=.*|${key}=${escaped}|" .env
  else
    printf '%s=%s\n' "$key" "$value" >> .env
  fi
}

printf 'Erzeuge sichere Datenbank- und API-Schlüssel …\n'
sh utils/generate-keys.sh --update-env >/dev/null
sh utils/add-new-auth-keys.sh --update-env >/dev/null

api_external_url="${public_url%/}/auth/v1"
proxy_domain="${public_url#*://}"
proxy_domain="${proxy_domain%%/*}"
proxy_domain="${proxy_domain%%:*}"
set_env SUPABASE_PUBLIC_URL "$public_url"
set_env API_EXTERNAL_URL "$api_external_url"
set_env SITE_URL "$public_url"
set_env PROXY_DOMAIN "$proxy_domain"
set_env API_GW_HTTP_PORT "${api_bind_ip}:8000"
set_env ENABLE_EMAIL_AUTOCONFIRM "true"

compose_file="$install_dir/docker-compose.yml"
for port_mapping in '- ${POSTGRES_PORT}:5432' '- ${POOLER_PROXY_PORT_TRANSACTION}:6543'; do
  grep -Fq -- "$port_mapping" "$compose_file" || fail "Unerwartetes Supabase-Portmapping; Installation abgebrochen, damit die Datenbank nicht versehentlich öffentlich wird."
done
sed -i \
  -e 's#- ${POSTGRES_PORT}:5432#- 127.0.0.1:${POSTGRES_PORT}:5432#' \
  -e 's#- ${POOLER_PROXY_PORT_TRANSACTION}:6543#- 127.0.0.1:${POOLER_PROXY_PORT_TRANSACTION}:6543#' \
  "$compose_file"
chmod 600 .env
printf '%s\n' "$supabase_ref" > .supabase-version
cp "$MIGRATION" ./todoapp-initial-schema.sql
cp "$BACKUP_SCRIPT" ./todoapp-backup.sh
chmod +x ./todoapp-backup.sh

printf 'Lade Container herunter und starte Supabase …\n'
docker compose pull
docker compose up -d --wait
docker compose exec -T db psql -U postgres -d postgres < ./todoapp-initial-schema.sql

publishable_key="$(grep '^SUPABASE_PUBLISHABLE_KEY=' .env | cut -d= -f2-)"
printf '\nSupabase ist installiert.\n'
printf 'Stack: %s\nURL: %s\nPublishable Key: %s\n' "$install_dir" "$public_url" "$publishable_key"
printf 'Die Datenbankports 5432/6543 sind nur lokal gebunden. Schütze Port 8000 mit VPN/Firewall und richte HTTPS ein.\n'
printf 'ToDoApp-Migration: %s/todoapp-initial-schema.sql\n' "$install_dir"
