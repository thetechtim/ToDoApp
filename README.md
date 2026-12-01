# ToDoApp

Eine private Aufgaben-App für iPhone, Android, Windows und Linux. Aufgaben funktionieren auch ohne Internet und werden zwischen Geräten abgeglichen, sobald sie denselben Server und dasselbe Konto verwenden.

## Was du brauchst

Für den Server brauchst du einen dauerhaft eingeschalteten Windows- oder Linux-Rechner, Docker und Git. Für den einfachen sicheren Zugriff von unterwegs empfehlen wir Tailscale auf dem Server und auf deinen Geräten. Für die iPhone-App brauchst du außerdem einen Mac mit Xcode. Du kannst den Windows-Client aber direkt auf deinem Windows-PC starten.

## Schnellstart: Server und Windows-App auf einem PC

Mit diesem Weg kannst du die App zunächst auf dem Windows-PC ausprobieren. Sie ist dabei nur auf diesem PC erreichbar.

### 1. Programme installieren und starten

1. Installiere [Docker Desktop](https://www.docker.com/products/docker-desktop/) und [Git for Windows](https://git-scm.com/download/win).
2. Starte Docker Desktop und warte, bis Docker betriebsbereit ist.
3. Öffne im Datei-Explorer den ToDoApp-Projektordner. Klicke oben in die Adresszeile, schreibe `powershell` und drücke Enter. Dadurch öffnet sich PowerShell direkt im richtigen Ordner.

### 2. Server installieren

Starte in diesem PowerShell-Fenster den Installer:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\server\install-windows.ps1
```

Ersetze `DEIN-NAME` durch deinen Windows-Benutzernamen. Der Installer stellt dir ein paar Fragen:

- **Installationsordner:** Mit Enter den vorgeschlagenen Ordner übernehmen.
- **IPv4-Adresse für API:** `127.0.0.1` eingeben. Das bedeutet: Zugriff nur von diesem PC.
- **Supabase-URL:** `http://127.0.0.1:8000` eingeben.

Der Installer lädt Supabase herunter, erstellt geheime Server-Schlüssel, richtet die ToDoApp-Datenbank ein und startet den Server. Am Ende zeigt er einen **Publishable Key** an. Kopiere diesen Schlüssel für den nächsten Schritt. Verwende niemals einen Schlüssel mit dem Namen `service_role` in der App.

### 3. Windows-App starten

Öffne eine zweite PowerShell im Projektordner (im Datei-Explorer wieder `powershell` in die Adresszeile eingeben) und führe aus:

```powershell
flutter doctor
flutter pub get
$supabaseUrl = "http://127.0.0.1:8000"
$publishableKey = "HIER_DEN_PUBLISHABLE_KEY_EINSETZEN"
flutter run -d windows "--dart-define=SUPABASE_URL=$supabaseUrl" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$publishableKey"
```

Ersetze den Beispieltext in `$publishableKey` durch den Schlüssel aus Schritt 2. Wenn Flutter meldet, dass Werkzeuge fehlen, installiere die von `flutter doctor` genannten Komponenten und starte die Befehle erneut.

Klicke in der App auf **Synchronisierung**, wähle **Konto anlegen** und gib deine E-Mail-Adresse und ein Passwort ein. Danach meldest du dich mit diesem Konto an. Die automatische Bestätigung ist für diese private Installation aktiviert.

## Zugriff vom iPhone und von anderen Geräten

Die lokale Adresse `127.0.0.1` funktioniert nur auf dem Server-PC. Für andere Geräte müssen diese den Server sicher erreichen können. Die folgende Anleitung verwendet Tailscale und HTTPS. Tailscale Serve stellt eine HTTPS-Adresse für Geräte in deinem privaten Tailscale-Netz bereit und leitet sie an Supabase auf dem Server weiter. Die Server- und iPhone-Geräte müssen im selben Tailscale-Netz angemeldet sein. [Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve)

### 1. Tailscale vorbereiten

1. Installiere [Tailscale](https://tailscale.com/download) auf dem Server und auf deinem iPhone. Melde beide mit demselben Tailscale-Konto an.
2. Öffne die Tailscale-Verwaltung im Browser. Aktiviere unter **DNS** sowohl **MagicDNS** als auch **HTTPS Certificates**. Tailscale erklärt diese Einstellung in der [HTTPS-Anleitung](https://tailscale.com/docs/how-to/set-up-https-certificates).
3. Notiere den vollständigen DNS-Namen des Servers. Du findest ihn in der Tailscale-Geräteliste. Er sieht ungefähr so aus: `mein-server.mein-netz.ts.net`.

Hinweis: Der Servername wird bei aktivierten HTTPS-Zertifikaten in einem öffentlichen Zertifikatsregister aufgeführt. Der Zugriff auf den Server bleibt trotzdem auf dein privates Tailscale-Netz begrenzt. Verwende deshalb keinen Servernamen mit privaten Informationen.

### 2. Supabase auf dem Server installieren

Starte im Projektordner den passenden Installer wie oben beschrieben. Bei den Fragen nimm diese Werte:

- **API-Adresse:** `127.0.0.1`
- **Supabase-URL:** `https://VOLLSTAENDIGER-SERVERNAME.ts.net`

Ersetze den Beispielnamen durch den vollständigen Namen aus Tailscale. Die Adresse muss mit `https://` beginnen. Notiere wieder den **Publishable Key**.

### 3. HTTPS-Weiterleitung einschalten

Nachdem der Installer Supabase gestartet hat, öffne auf einem Windows-Server PowerShell **als Administrator** oder auf einem Linux-Server ein Terminal und führe aus:

```sh
tailscale serve --bg 8000
tailscale serve status
```

Falls Tailscale fragt, ob HTTPS aktiviert werden soll, folge dem angezeigten Link und bestätige die Aktivierung. Die Statusausgabe zeigt die HTTPS-Adresse. Sie muss mit der Supabase-URL aus Schritt 2 übereinstimmen. Tailscale Serve läuft nach einem Neustart im Hintergrund weiter. [Tailscale Serve-Befehle](https://tailscale.com/docs/reference/tailscale-cli/serve)

### 4. App auf weiteren Geräten starten

Auf jedem Gerät muss Tailscale installiert und mit demselben Netz verbunden sein. Verwende in der ToDoApp immer dieselbe HTTPS-Adresse und denselben Publishable Key wie auf dem Server. Melde dich auf allen Geräten mit demselben ToDoApp-Konto an.

Auf Windows sieht der Startbefehl so aus:

```powershell
$supabaseUrl = "https://VOLLSTAENDIGER-SERVERNAME.ts.net"
$publishableKey = "DEIN_PUBLISHABLE_KEY"
flutter run -d windows "--dart-define=SUPABASE_URL=$supabaseUrl" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$publishableKey"
```

Ersetze die beiden Beispielwerte. Für Android kannst du statt `-d windows` `-d android` verwenden, wenn Android Studio und die Android-Werkzeuge installiert sind. Unter Linux kannst du den Desktop-Client mit `-d linux` starten. Verbinde das iPhone per USB mit einem Mac, installiere dort Flutter und Xcode und starte im Projektordner:

```sh
flutter pub get
flutter devices
flutter run -d GERAETENAME \\
  --dart-define=SUPABASE_URL=https://VOLLSTAENDIGER-SERVERNAME.ts.net \\
  --dart-define=SUPABASE_PUBLISHABLE_KEY=DEIN_PUBLISHABLE_KEY
```

Ersetze `GERAETENAME` durch die Gerätekennung aus `flutter devices` und setze deine HTTPS-Adresse sowie deinen Publishable Key ein. Die iPhone-App kann nur auf einem Mac mit Xcode gebaut und installiert werden.

## Linux-Server statt Windows

Installiere Docker Engine mit Docker Compose v2, Git, OpenSSL und Tailscale auf dem Linux-Rechner. Melde ihn bei Tailscale an und führe im ToDoApp-Projektordner aus:

```bash
bash server/install-linux.sh
```

Für den Zugriff über mehrere Geräte beantworte die Fragen mit denselben Werten wie oben: API-Adresse `127.0.0.1` und die vollständige Tailscale-HTTPS-Adresse. Nach erfolgreicher Installation starte die Weiterleitung:

```bash
tailscale serve --bg 8000
tailscale serve status
```

Der Server muss eingeschaltet sein und mit Tailscale verbunden bleiben, damit die Geräte synchronisieren können. Die Datenbank selbst wird vom Installer nur für lokale Verbindungen freigegeben.

## Backups

Backups schützen deine Aufgaben, falls der Server oder seine Festplatte ausfällt. Bewahre sie auf einem anderen Laufwerk oder Speichergerät auf.

Unter Windows erstellt dieser Befehl eine Sicherung im Ordner `ToDoApp-Backups` deines Benutzerordners:

```powershell
& "$HOME\ToDoApp-Supabase\todoapp-backup-windows.ps1"
```

Unter Linux kannst du im Projektordner ein Backup mit folgendem Befehl erstellen. Passe den Speicherort für Backups an ein zweites Laufwerk an:

```bash
SUPABASE_STACK_DIR="$HOME/todoapp-supabase" TODOAPP_BACKUP_DIR="/pfad/zu/deinem/backup-laufwerk" bash supabase/backup.sh
```

Plane regelmäßige Backups ein. Die Installer richten keinen Backup-Zeitplan ein.

## iPhone-Widget

Der Start der iPhone-App richtet das Widget noch nicht automatisch ein. Dafür muss in Xcode zusätzlich ein Widget-Extension-Target erstellt werden. Die nötigen Quelldateien, App-Group-ID und Xcode-Einstellungen stehen in `ios/WidgetExtension` sowie in `ios/Runner/Runner.entitlements`. iOS aktualisiert Widgets selbstständig, aber nicht unbedingt sofort. Öffne die App, damit sie neue Aufgaben vom Server abholt.

## Windows- und Linux-Desktop-App

Beim ersten Start versucht die Desktop-App, sich für den automatischen Start bei der Benutzeranmeldung einzutragen. Sie zeigt dann eine Systemmeldung mit den nächsten offenen Aufgaben. Du kannst die App jederzeit öffnen, um alle Todos zu sehen.

