# ToDoApp

Eine private, offline-fähige Aufgaben-App für iOS, Android, Windows und Linux. Flutter stellt die gemeinsame App bereit. SQLite speichert Aufgaben lokal; ein selbst gehostetes Supabase synchronisiert sie über Geräte hinweg.

## Voraussetzungen

- Flutter SDK 3.50 oder neuer und Git
- Für iPhone-Builds: ein Mac mit unterstütztem macOS und Xcode
- Für den Heimserver: ein ständig erreichbarer Linux-Rechner oder NAS mit Docker; Supabase empfiehlt mindestens 4 GB RAM und 40 GB SSD
- Ein privates VPN (zum Beispiel Tailscale), mit dem alle Geräte den Heimserver sicher erreichen

## Lokal starten

1. `flutter doctor` ausführen und fehlende Plattformwerkzeuge installieren.
2. `flutter pub get` und anschließend `flutter run` ausführen.
3. Die SQL-Datei `supabase/migrations/202612010001_initial_schema.sql` in der selbst gehosteten Supabase-Datenbank ausführen.
4. Für Server-Sync die App mit den Dart-Defines `SUPABASE_URL` und `SUPABASE_PUBLISHABLE_KEY` starten. Ohne diese Angaben bleibt sie lokal nutzbar.

Beispiel für PowerShell:

```powershell
flutter run --dart-define=SUPABASE_URL=https://supabase.example.tailnet --dart-define=SUPABASE_PUBLISHABLE_KEY=dein-publishable-key
```

Nur den Publishable/Anon-Key in die App geben, niemals den `service_role`-Schlüssel. Die RLS-Regeln in der Migration begrenzen Daten auf das angemeldete Konto.

## Heimserver und Backups

Supabase mit dem offiziellen Docker-Compose-Setup auf dem NAS oder Linux-Rechner installieren. Den Supabase-Endpunkt nur im privaten VPN erreichbar machen, HTTPS konfigurieren und System sowie Supabase regelmäßig aktualisieren. Supabase Self-Hosting enthält keine verwalteten Backups.

Das Skript `supabase/backup.sh` erstellt einen PostgreSQL-Dump. Auf dem Server `SUPABASE_STACK_DIR` auf den Ordner des offiziellen Supabase-Compose-Setups und `TODOAPP_BACKUP_DIR` auf ein zweites Speichermedium setzen. Das Skript ausführbar machen und täglich per Cron starten, zum Beispiel:

```cron
0 3 * * * SUPABASE_STACK_DIR=/opt/supabase-project TODOAPP_BACKUP_DIR=/mnt/backup/supabase /opt/todoapp/supabase/backup.sh
```

## iPhone-Widget

In Xcode ein Widget-Extension-Target mit der Bundle-ID `<Runner-Bundle-ID>.WidgetExtension` anlegen. `ios/WidgetExtension/NextTasksWidget.swift` in das Target aufnehmen und eine App Group namens `group.com.todoapp.shared` sowohl für Runner als auch Widget-Extension aktivieren. Für den Runner `CODE_SIGN_ENTITLEMENTS` auf `Runner/Runner.entitlements`, für die Extension auf `WidgetExtension/NextTasksWidget.entitlements` setzen. Das Widget zeigt eine lokale Momentaufnahme und wird durch iOS zeitversetzt aktualisiert; öffne die App, damit sie neue Serveränderungen abholt.

## Windows und Linux

Die Desktop-App trägt sich beim Benutzer-Login in den Autostart ein und zeigt danach eine Systemmeldung mit den drei nächsten offenen Todos. Die App kann außerdem jederzeit regulär geöffnet werden, um alle Todos zu sehen.
