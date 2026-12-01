#!/usr/bin/env bash
set -euo pipefail

SUPABASE_STACK_DIR="${SUPABASE_STACK_DIR:-/opt/supabase-project}"
TODOAPP_BACKUP_DIR="${TODOAPP_BACKUP_DIR:-/mnt/backup/supabase}"

if [[ ! -f "$SUPABASE_STACK_DIR/docker-compose.yml" ]]; then
  echo "Supabase Docker-Compose-Datei nicht gefunden: $SUPABASE_STACK_DIR/docker-compose.yml" >&2
  exit 1
fi

mkdir -p "$TODOAPP_BACKUP_DIR"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
destination="$TODOAPP_BACKUP_DIR/postgres-$timestamp.dump"
temporary="$destination.tmp"

if ! docker compose --project-directory "$SUPABASE_STACK_DIR" \
  -f "$SUPABASE_STACK_DIR/docker-compose.yml" exec -T db \
  pg_dump -U postgres -d postgres --format=custom > "$temporary"; then
  rm -f "$temporary"
  echo "Datenbank-Backup fehlgeschlagen." >&2
  exit 1
fi

mv "$temporary" "$destination"
echo "Backup erstellt: $destination"
