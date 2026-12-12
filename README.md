# Network-Core-MK1

Ein-Klick-Einrichtung für einen **GL.iNet Brume 2 (GL-MT2500, OpenWrt)**: Das Skript installiert alle Programme, richtet den Autostart ein und stellt die Statusseite **„Netzwerk-Core“** bereit – mit Kacheln, Statusanzeige, Versionsnummer und Update-Buttons.

![Oberfläche des Netzwerk-Core](docs/oberflaeche.png)

## Was wird installiert?

- `nano`, `mosquitto` (MQTT-Broker, Port 1883)
- 21 Anwendungen aus GitHub, jeweils mit Autostart (procd)
- die Statusseite **Netzwerk-Core** auf Port **8090**

| Anwendung | Port |
|---|---|
| MQTT Flow-Planer | 8020 |
| MQTT-Dashboard (MK4) | 5001 |
| MQTT Makro-Zentrale | 8010 |
| MQTT-Diagram | 5000 |
| Netzwerkplaner | 8086 (nicht 8080: dort läuft die Router-Oberfläche) |
| Drucker-Dashboard (BambuLab MK6) | 8000 |
| Wetter-Outfit | 8095 |
| System-Monitor MQTT | 8096 |
| Huawei-Solar-Dashboard | 8093 |
| Matter-MQTT-Bridge | 8098 (braucht einen Matter Server, siehe Repo) |
| HmIP-MQTT-Bridge | 8099 |
| Bosch-WP-Dashboard | 8084 |
| Energie-Dashboard | 8100 |
| MQTT Kachel-Dashboard | 8085 |
| Klingelbildschirm (MK3) | 8081 / 8082 (Anzeigen), 8083 (Einrichtung, Button *Öffnen*) |
| Rohrleitungsplan | 8087 |
| KabelManager | 8088 |
| Ablaufplan-Editor | 8089 |
| OverWatch MK2 (ohne SMS-Modem) | 8094 |
| Netzwerk-Chat | 8092 |
| HomeKit2MQTT | 51888 (HomeKit 51826) |

## Installation

Router per SSH erreichen (`ssh root@192.168.8.1`), Skript auf den Router kopieren und einmal ausführen:

```sh
scp -O -r netzwerk-core-install.sh root@192.168.8.1:/root/
ssh root@192.168.8.1 "sh /root/netzwerk-core-install.sh"
```

Der Schalter `-O` ist beim Brume 2 nötig: Neuere `scp`-Versionen übertragen per SFTP, das der Router (Dropbear) nicht anbietet. Mit `-O` nutzt `scp` das klassische Protokoll.

Der Router braucht dafür Internet. Fehlt es, setzt sich die Installation beim nächsten Start automatisch fort. Das Log liegt unter `/root/Netzwerk-Core/install.log`.

Danach ist die Statusseite unter `http://<Router-IP>:8090/` erreichbar.

## Installation auf Ubuntu

Das Skript läuft ohne Änderung auch auf einem frisch installierten Ubuntu (oder Debian) mit systemd, auf PC, Server, Raspberry Pi oder in einer VM. Es erkennt das System selbst:

```sh
scp netzwerk-core-install.sh benutzer@<IP>:~/
ssh benutzer@<IP>
sudo sh netzwerk-core-install.sh
```

Was auf Ubuntu anders ist als auf dem Brume 2:

- Pakete kommen per `apt` (`nano`, `curl`, `python3`, `python3-pip`, `mosquitto`, bei Bedarf `ffmpeg`, `nodejs`). Mosquitto bekommt die Datei `/etc/mosquitto/conf.d/netzwerk-core.conf` (Port 1883, anonym wie auf dem Brume).
- Jede Anwendung läuft als systemd-Dienst `nc-<Name>`. Protokoll: `journalctl -u nc-<Name>`. Neustart: Button im Einstellungsfenster oder `systemctl restart nc-<Name>`.
- Die Netzwerk-Umstellung (Bridge, DHCP-Server) entfällt, die Kachel *Netzwerk* erscheint nicht. Netzwerk und DHCP verwaltet Ubuntu selbst.
- Bereits vorhandene Dienste werden nicht übernommen (nur auf dem Brume). Der Klingelbildschirm läuft direkt aus `klingel_server.py`.
- Ist die Firewall `ufw` aktiv, öffnet das Skript die Ports der installierten Anwendungen selbst.
- Der Pfad bleibt `/root/Netzwerk-Core`. Die Statusseite liegt unter `http://<IP>:8090/`.
- Selbst-Update, Backup, Passwortschutz und Update-Anzeige funktionieren wie auf dem Brume.

## Netzwerkmodus

Am Ende stellt das Skript den Router auf **Netzwerkteilnehmer ohne Routing** um: LAN- und WAN-Port liegen in einer Bridge, die IP kommt per DHCP, der eigene DHCP-Server ist aus.

- Neue IP: in der DHCP-Liste des Hauptrouters nachsehen (Hostname `GL-MT2500`).
- Notfalladresse (falls kein DHCP-Server im Netz ist): `192.168.8.1` (bzw. `192.168.88.1`, wenn das Uplink-Netz 192.168.8.x ist).
- DHCP-Server einschalten: Button auf der Statusseite oder `sh /root/Netzwerk-Core/bin/nc-network.sh dhcp-on`.
- Umstellung überspringen: `NC_SKIP_NETWORK=1 sh netzwerk-core-install.sh`
- Originalzustand wiederherstellen: `sh /root/Netzwerk-Core/bin/nc-network.sh restore`

## Updates

- **Anwendungen:** Button *Update* im Einstellungsfenster der Kachel (⚙) bzw. *Alle aktualisieren* oben. Die Apps werden aus ihren GitHub-Repos neu geladen, Einstellungen und Daten bleiben erhalten. Das Badge *Update verfügbar* erscheint, sobald ein neuer Stand im Repo liegt.
- **Dieses Skript:** Button *Skript aktualisieren* lädt die neueste `netzwerk-core-install.sh` aus diesem Repo und führt sie im Update-Modus aus. Erneuert werden Hilfsskripte, Statusseite und App-Liste (eigene Einträge in `apps.conf` bleiben erhalten); neue Apps werden nachinstalliert. Netzwerk, Mosquitto und App-Daten bleiben unberührt. Bei einem Fehler erfolgt ein automatischer Rollback (Sicherung unter `/root/Netzwerk-Core/backup-core/`). Das Badge *Skript-Update … verfügbar* erscheint, wenn die Versionsnummer `NC_VERSION` auf GitHub höher ist.

> Die Versionen vor 1.4.0 kennen den Update-Modus noch nicht: Einmalig die neue Version manuell ausführen, danach geht es per Button.

Manuell im Update-Modus: `NC_SELF_UPDATE=1 sh netzwerk-core-install.sh`

## Einstellungsfenster je Dienst

Die Kacheln sind in Gruppen geordnet (IoT / SmartHome, Planungs Tools, Werkstatt, Sonstiges). Jede kompakte Kachel zeigt das Logo des Dienstes (ein im Programmordner mitgeliefertes Symbol wie `icon.svg`, `icon.png` oder `favicon.ico`, sonst ein passend erzeugtes), Name, Version, Status (farbiger Punkt am Logo) und den Button *Öffnen*. Alles Weitere steckt im Einstellungsfenster (Zahnrad ⚙, ein orangefarbener Punkt zeigt ein verfügbares Update an): Status, Port, Version, *Update/Installieren*, *Deinstallieren*, *Hilfe* (nur HomeKit2MQTT) sowie Sichern und Einspielen der Einstellungen und Daten.

![Einstellungsfenster](docs/einstellungen.png)

### Einstellungen und Daten sichern / einspielen

- **Sichern (ZIP):** lädt alle Einstellungs- und Datendateien des Dienstes als ZIP herunter, z. B. `config.json`, Datenbanken, Ordner `data/` und hochgeladene Bilder (beim Wetter-Outfit die Kleidungs-Datenbank samt Bildern, bei HomeKit2MQTT auch die Kopplungsdaten, beim Klingelbildschirm die `config.ini`). Das ZIP kann Zugangsdaten (z. B. MQTT-Passwörter) enthalten und sollte entsprechend aufbewahrt werden.
- **Hochladen:** spielt ein solches ZIP oder eine einzelne Einstellungsdatei (z. B. `config.json`) ein. Vorher legt der Netzwerk-Core automatisch eine Sicherung unter `/root/Netzwerk-Core/backup-data/` an (die letzten 3 je Dienst), danach startet der Dienst neu. Ein ZIP eines anderen Dienstes wird abgelehnt, Programmdateien werden nie überschrieben.
- Hinweis: Welche Dateien als Daten gelten, merkt sich der Netzwerk-Core beim Installieren/Aktualisieren eines Dienstes. Bei bereits installierten Diensten ist die Erkennung nach dem nächsten *Update* am genauesten; Standard-Dateien (`config.json`, `*.db`, `data/`, `uploads/` …) werden immer erkannt.

### Deinstallieren und Hilfe

- **Deinstallieren:** Im Einstellungsfenster. Autostart und Dienst werden entfernt; auf Wunsch werden auch Einstellungen und Daten gelöscht (sonst bleiben sie für eine spätere Neuinstallation erhalten). Deinstallierte Dienste werden von *Alle aktualisieren* und beim Skript-Update nicht wieder installiert; mit *Installieren* auf der Kachel kommen sie zurück.
- **HomeKit2MQTT-Hilfe:** Im Einstellungsfenster gibt es einen Button *Hilfe* mit der Einrichtung Schritt für Schritt und den aktuellen Zugangsdaten (HomeKit-Code, Bridge-ID, Web-Login, Ports).

![HomeKit2MQTT-Hilfe](docs/homekit-hilfe.png)

## Sicherheit der Statusseite

- **Passwort:** Über den Button *Passwort* oben rechts lässt sich ein Passwort für die Statusseite festlegen (Benutzer `admin`, mindestens 8 Zeichen, gespeichert als gesalzener Hash in `/root/Netzwerk-Core/auth.json`). Ohne Passwort kann jedes Gerät im Netzwerk Dienste installieren, aktualisieren oder entfernen. Die Seiten der einzelnen Dienste sind davon nicht betroffen.
- **Sichern, Hochladen, HomeKit-Hilfe:** Diese Funktionen enthalten Zugangsdaten und sind erst nutzbar, wenn ein Passwort gesetzt ist.
- **Schutz vor fremden Webseiten:** Alle ändernden Aktionen werden nur angenommen, wenn sie von der Statusseite selbst kommen (Herkunftsprüfung). Eine fremde Webseite im Browser kann damit keine Aktionen auslösen.
- **Einspielen einer Sicherung:** Es werden nur Einstellungs- und Datendateien übernommen (z. B. `.json`, `.ini`, `.db`, Bilder), nie Programmcode wie `.py`, `.js` oder `.sh`.
- **Passwort vergessen:** `rm /root/Netzwerk-Core/auth.json` per SSH, dann ist die Seite wieder ohne Passwort erreichbar.
- **Mosquitto:** Der Broker läuft bewusst ohne Anmeldung im lokalen Netz, damit sich alle Dienste ohne Zugangsdaten verbinden. Wer das ändern möchte, richtet in `/etc/mosquitto/mosquitto.conf` eine `password_file` ein und trägt die Zugangsdaten in den Diensten ein.

## Bereits vorhandene Dienste übernehmen

Läuft auf dem Router schon einer der Dienste, der ohne dieses Script eingerichtet wurde (z. B. in `/root/Outfit-Dashboard`), wird er beim Installieren automatisch erkannt und **übernommen**:

- Ordner, Dateien und Einstellungen bleiben unverändert am bisherigen Ort. Im Verzeichnis `apps/` entsteht nur eine Verknüpfung, die Kachel zeigt auf den bestehenden Dienst.
- Port und Status stammen vom laufenden Dienst bzw. aus dessen `config.json`; der bisherige Autostart-Dienst läuft weiter und wird vom Neustart-Button der Kachel mitgesteuert.
- Die Kachel zeigt „Update verfügbar“, bis der Dienst einmal über Netzwerk-Core aktualisiert wurde. Dabei wird vorher eine Sicherung des Ordners unter `/root/Netzwerk-Core/backup-adopted/` angelegt, Einstellungsdateien bleiben erhalten, der bisherige Autostart wird durch den von Netzwerk-Core ersetzt (die alte Datei bleibt, nur deaktiviert).
- Beim Deinstallieren einer übernommenen Installation wird nur die Verknüpfung gelöst; der ursprüngliche Ordner bleibt erhalten.
- Nicht übernommen wird HomeKit2MQTT (eigene Daten und Zugangsdaten werden vom Script angelegt).

## Neue Anwendung hinzufügen

Eine Zeile in `/root/Netzwerk-Core/apps.conf` ergänzen (Format steht in der Kopfzeile der Datei) und auf der Statusseite *Installieren* klicken. Private Repos: GitHub-Token in `/root/Netzwerk-Core/github_token` ablegen.

## Verzeichnisse

| Pfad | Inhalt |
|---|---|
| `/root/Netzwerk-Core/apps/` | die installierten Anwendungen |
| `/root/Netzwerk-Core/bin/` | Hilfsskripte und Statusseite |
| `/root/Netzwerk-Core/apps.conf` | App-Liste |
| `/root/Netzwerk-Core/update.log`, `install.log` | Protokolle |

## Fehlersuche

```sh
cat /root/Netzwerk-Core/install.log
logread | grep nc-
/etc/init.d/nc-<id> restart
```
