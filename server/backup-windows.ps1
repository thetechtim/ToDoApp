param(
    [string] $StackDirectory = (Join-Path $HOME 'ToDoApp-Supabase'),
    [string] $BackupDirectory = (Join-Path $HOME 'ToDoApp-Backups')
)

$ErrorActionPreference = 'Stop'
$composeFile = Join-Path $StackDirectory 'docker-compose.yml'
if (-not (Test-Path -LiteralPath $composeFile)) {
    throw "Supabase-Compose-Datei nicht gefunden: $composeFile"
}

New-Item -ItemType Directory -Force -Path $BackupDirectory | Out-Null
$stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$backupFile = Join-Path $BackupDirectory "todoapp-$stamp.dump"
$containerTemp = '/tmp/todoapp-backup.dump'

docker compose -f $composeFile exec -T db sh -lc "pg_dump -U postgres -d postgres --format=custom > $containerTemp"
if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL-Backup konnte nicht erstellt werden.' }
try {
    docker compose -f $composeFile cp "db:$containerTemp" $backupFile
    if ($LASTEXITCODE -ne 0) { throw 'Backup konnte nicht auf den Windows-Rechner kopiert werden.' }
}
finally {
    docker compose -f $composeFile exec -T db rm -f $containerTemp | Out-Null
}

Write-Host "Backup gespeichert: $backupFile"
