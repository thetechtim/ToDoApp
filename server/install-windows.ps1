param(
    [string] $InstallDirectory = (Join-Path $HOME 'ToDoApp-Supabase')
)

$ErrorActionPreference = 'Stop'
$repoUrl = 'https://github.com/supabase/supabase.git'
$appRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$migration = Join-Path $appRoot 'supabase/migrations/202612010001_initial_schema.sql'
$backupScript = Join-Path $PSScriptRoot 'backup-windows.ps1'

foreach ($name in @('git', 'docker')) {
    if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
        throw "$name fehlt. Installiere Git for Windows und Docker Desktop mit Linux-Containern."
    }
}
if (-not (Test-Path -LiteralPath $migration)) { throw "ToDoApp-Migration nicht gefunden: $migration" }
if (-not (Test-Path -LiteralPath $backupScript)) { throw "Backup-Skript nicht gefunden: $backupScript" }
docker compose version | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Docker Compose v2 ist nicht verfügbar.' }
docker info | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Docker Desktop läuft nicht.' }
if (Test-Path -LiteralPath $InstallDirectory) { throw "Zielordner existiert bereits: $InstallDirectory. Wähle einen neuen Ordner." }

$defaultIp = '127.0.0.1'
$apiBindIp = Read-Host "IPv4-Adresse für den API-Zugriff (127.0.0.1 nur auf diesem PC; VPN-IP für Geräte) [$defaultIp]"
if ([string]::IsNullOrWhiteSpace($apiBindIp)) { $apiBindIp = $defaultIp }
$parsedIp = $null
if (-not [System.Net.IPAddress]::TryParse($apiBindIp, [ref]$parsedIp) -or $parsedIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'Bitte eine gültige IPv4-Adresse angeben.'
}

$publicUrl = Read-Host 'Supabase-URL, die alle Geräte erreichen (für iPhone gültige HTTPS-Adresse empfohlen) [https://todo.example.com]'
if ([string]::IsNullOrWhiteSpace($publicUrl)) { $publicUrl = 'https://todo.example.com' }
$uri = $null
if (-not [Uri]::TryCreate($publicUrl, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -notin @('http', 'https')) {
    throw 'Die URL muss mit http:// oder https:// beginnen.'
}

$gitExe = (Get-Command git).Source
$gitRoot = Split-Path (Split-Path $gitExe -Parent) -Parent
$bash = Join-Path $gitRoot 'bin/bash.exe'
if (-not (Test-Path -LiteralPath $bash)) { throw 'Git Bash wurde nicht gefunden. Bitte Git for Windows vollständig installieren.' }

$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('todoapp-supabase-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpRoot | Out-Null
try {
    $tags = git ls-remote --tags --refs $repoUrl 'refs/tags/self-hosted/v*'
    if ($LASTEXITCODE -ne 0) { throw 'Supabase-Versionen konnten nicht von GitHub gelesen werden.' }
    $refs = @($tags | ForEach-Object { ($_ -split 'refs/tags/')[-1] } | Where-Object { $_ -match '^self-hosted/v\d+(\.\d+)*$' })
    $supabaseRef = $refs | Sort-Object { [version]($_ -replace '^self-hosted/v', '') } -Descending | Select-Object -First 1
    if (-not $supabaseRef) { throw 'Kein offizieller Supabase self-hosted Release-Tag gefunden.' }

    $clonePath = Join-Path $tmpRoot 'source'
    git -c core.autocrlf=false clone --depth 1 --filter=blob:none --sparse --branch $supabaseRef $repoUrl $clonePath
    if ($LASTEXITCODE -ne 0) { throw 'Supabase-Vorlage konnte nicht geladen werden.' }
    git -C $clonePath config core.autocrlf false
    git -C $clonePath sparse-checkout set docker
    if ($LASTEXITCODE -ne 0) { throw 'Supabase-Docker-Vorlage konnte nicht ausgecheckt werden.' }

    New-Item -ItemType Directory -Path $InstallDirectory | Out-Null
    Copy-Item -Path (Join-Path $clonePath 'docker/*') -Destination $InstallDirectory -Recurse -Force
    $envFile = Join-Path $InstallDirectory '.env'
    Copy-Item (Join-Path $InstallDirectory '.env.example') $envFile
    Push-Location $InstallDirectory
    try {
        Write-Host 'Erzeuge sichere Datenbank- und API-Schlüssel …'
        & $bash utils/generate-keys.sh --update-env > $null
        if ($LASTEXITCODE -ne 0) { throw 'Schlüsselerzeugung ist fehlgeschlagen.' }
        & $bash utils/add-new-auth-keys.sh --update-env > $null
        if ($LASTEXITCODE -ne 0) { throw 'Erzeugung der Auth-Schlüssel ist fehlgeschlagen.' }

        $apiExternalUrl = $publicUrl.TrimEnd('/') + '/auth/v1'
        $proxyDomain = $uri.Host
        $values = [ordered]@{
            SUPABASE_PUBLIC_URL = $publicUrl.TrimEnd('/')
            API_EXTERNAL_URL = $apiExternalUrl
            SITE_URL = $publicUrl.TrimEnd('/')
            PROXY_DOMAIN = $proxyDomain
            API_GW_HTTP_PORT = "${apiBindIp}:8000"
            ENABLE_EMAIL_AUTOCONFIRM = 'true'
        }
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.AddRange([string[]][System.IO.File]::ReadAllLines($envFile))
        foreach ($entry in $values.GetEnumerator()) {
            $pattern = '^' + [regex]::Escape($entry.Key) + '='
            $found = $false
            for ($i = 0; $i -lt $lines.Count; $i++) {
                if ($lines[$i] -match $pattern) { $lines[$i] = "$($entry.Key)=$($entry.Value)"; $found = $true }
            }
            if (-not $found) { $lines.Add("$($entry.Key)=$($entry.Value)") }
        }
        [System.IO.File]::WriteAllLines($envFile, $lines, [System.Text.UTF8Encoding]::new($false))
        $acl = Get-Acl $envFile
        $acl.SetAccessRuleProtection($true, $false)
        $acl.Access | ForEach-Object { [void]$acl.RemoveAccessRule($_) }
        $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($user, 'FullControl', 'Allow')
        $acl.SetAccessRule($rule)
        Set-Acl -LiteralPath $envFile -AclObject $acl

        $composeFile = Join-Path $InstallDirectory 'docker-compose.yml'
        $compose = [System.IO.File]::ReadAllText($composeFile)
        $postgresPattern = '(?m)^(\s*)-\s*["'']?\$\{POSTGRES_PORT\}:5432["'']?\s*$'
        $poolerPattern = '(?m)^(\s*)-\s*["'']?\$\{POOLER_PROXY_PORT_TRANSACTION\}:6543["'']?\s*$'
        if ($compose -notmatch $postgresPattern -or $compose -notmatch $poolerPattern) {
            throw 'Unbekannte Supabase-Portzuordnung. Abbruch, damit Datenbankports nicht versehentlich öffentlich erreichbar sind.'
        }
        $compose = [regex]::Replace($compose, $postgresPattern, { param($m) $m.Groups[1].Value + '- "127.0.0.1:${POSTGRES_PORT}:5432"' })
        $compose = [regex]::Replace($compose, $poolerPattern, { param($m) $m.Groups[1].Value + '- "127.0.0.1:${POOLER_PROXY_PORT_TRANSACTION}:6543"' })
        [System.IO.File]::WriteAllText($composeFile, $compose.Replace("`r`n", "`n"), [System.Text.UTF8Encoding]::new($false))

        Set-Content -LiteralPath (Join-Path $InstallDirectory '.supabase-version') -Value $supabaseRef -NoNewline
        Copy-Item $migration (Join-Path $InstallDirectory 'todoapp-initial-schema.sql')
        Copy-Item $backupScript (Join-Path $InstallDirectory 'todoapp-backup-windows.ps1')
        Copy-Item (Join-Path $appRoot 'supabase/backup.sh') (Join-Path $InstallDirectory 'todoapp-backup.sh')

        Write-Host 'Lade Container herunter und starte Supabase …'
        docker compose pull
        if ($LASTEXITCODE -ne 0) { throw 'Container konnten nicht geladen werden.' }
        docker compose up -d --wait
        if ($LASTEXITCODE -ne 0) { throw 'Supabase konnte nicht gestartet werden.' }
        docker compose cp (Join-Path $InstallDirectory 'todoapp-initial-schema.sql') 'db:/tmp/todoapp-initial-schema.sql'
        if ($LASTEXITCODE -ne 0) { throw 'ToDoApp-Datenbankschema konnte nicht zum Datenbankcontainer kopiert werden.' }
        docker compose exec -T db psql -U postgres -d postgres -f /tmp/todoapp-initial-schema.sql
        if ($LASTEXITCODE -ne 0) { throw 'ToDoApp-Datenbankschema konnte nicht eingerichtet werden.' }
        docker compose exec -T db rm -f /tmp/todoapp-initial-schema.sql | Out-Null
    }
    finally { Pop-Location }

    $publishableKey = (Select-String -Path $envFile -Pattern '^SUPABASE_PUBLISHABLE_KEY=' | Select-Object -First 1).Line -replace '^SUPABASE_PUBLISHABLE_KEY=', ''
    Write-Host "`nSupabase ist installiert."
    Write-Host "Stack: $InstallDirectory"
    Write-Host "URL: $($publicUrl.TrimEnd('/'))"
    Write-Host "Publishable Key: $publishableKey"
    Write-Host 'Datenbankports 5432/6543 sind nur lokal gebunden. Schütze den API-Port mit VPN/Firewall und richte HTTPS ein.'
    Write-Host "Backup: $InstallDirectory\todoapp-backup-windows.ps1"
}
finally {
    if (Test-Path -LiteralPath $tmpRoot) { Remove-Item -LiteralPath $tmpRoot -Recurse -Force }
}
