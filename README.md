# Network-Core-MK1

Einrichtung für einen **GL.iNet Brume 2 (GL-MT2500, OpenWrt)** oder **Ubuntu/Debian**: Das Skript richtet Basis-Pakete und die Statusseite **„Netzwerk-Core“** (Version **2.2.7**) ein. Die Dienste wählst du danach selbst auf der Statusseite aus – mit Kacheln, Statusanzeige, Versionsnummer, Stoppen/Starten, Update-Buttons und Verschieben auf andere Systeme.

![Oberfläche des Netzwerk-Core](docs/oberflaeche.png)

## Was wird installiert?

- `nano`, `mosquitto` (MQTT-Broker, Port 1883)
- bis zu 28 Anwendungen aus GitHub (Katalog), jeweils mit Autostart – **nur die, die du installierst** (siehe unten)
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
| Sentinel MK2 (Bewegungserkennung, braucht numpy und ffmpeg; Port 8101, weil 8098 die Matter-Bridge nutzt) | 8101 |
| Küchen-Dashboard (Geschirrspüler, Induktionskochfeld und Xiaomi-Fritteuse, braucht Python 3.13, siehe unten) | 8105 |
| Huawei-Wallbox-Dashboard (11-kW-Wallbox, Modbus; optional OCPP auf Port 8887 – Port 8095 des Repos ist durch das Wetter-Outfit belegt, der Netzwerk-Core nutzt 8106) | 8106 |
| Skoda-Dashboard (Fahrzeugdaten über die MyŠkoda-API, braucht Internet; Schlüssel und VIN in den Einstellungen) | 8110 |
| Cupra-Dashboard (Fahrzeugdaten über das EU-Data-Act-Portal, braucht Internet; Zugangsdaten in den Einstellungen) | 8112 |
| BT-Anwesenheit (Bluetooth-Anwesenheit per MQTT, siehe unten) | 8122 |
| NAS-Dashboard (Ordner im Netzwerk freigeben, siehe unten; Dateizugriff über WebDAV auf Port 8121) | 8120 / 8121 |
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

## NAS-Dashboard

Gibt einzelne Ordner von angeschlossenen Datenlaufwerken im Netzwerk frei (eigene Benutzer, Rechte je Freigabe). Das Programm selbst ist für Windows geschrieben; der Netzwerk-Core startet es unter Linux mit einer eigenen Schicht (`bin/nc-nas.py`).

- **Anmelden:** Seite auf Port 8120 öffnen. Das Erstkennwort steht nur auf dem System selbst: `cat /root/Netzwerk-Core/nas-kennwort.txt`. Nach dem Ändern des Kennworts wird die Datei gelöscht.
- **Laufwerke:** Angeboten werden nur Datenträger, die unter `/mnt`, `/media`, `/run/media`, `/tmp/mountd`, `/srv` oder `/data` eingehängt sind (ext2/3/4, vfat, exFAT, NTFS, btrfs, XFS, F2FS, HFS+). Die Systempartition und ganze Laufwerke sind nicht freigebbar. Das Einhängen übernimmt das System, nicht das NAS-Dashboard.
- **Zugriff auf die Dateien:** `http://<IP>:8121/<Freigabe>` (WebDAV).
- **Grenzen:** Der Dienst läuft als root und überträgt unverschlüsselt (HTTP) – nur im eigenen Netz verwenden, keine Portweiterleitung. Beim Verschieben auf ein anderes System ziehen Benutzer und Freigaben mit, die Dateien nicht; die Freigaben werden erst aktiv, wenn das Laufwerk dort angesteckt ist.

## BT-Anwesenheit

- **Umstieg von der Kachel „Anwesenheit“ (2.2.5):** Nach dem Update des Netzwerk-Cores an der Kachel *Update* drücken. Personen, Einstellungen und Passwort werden übernommen.

- **Hardware:** Das System braucht Bluetooth. Der Brume 2 hat keines; dort ist ein USB-Bluetooth-Adapter nötig, den OpenWrt unterstützt.
- **Unterstützung:** Die App ist für Windows und macOS geschrieben. Unter Linux (BlueZ) ist der Betrieb nicht offiziell vorgesehen und noch nicht mit echter Hardware getestet. Auf dem Router kann dem Python die Unterstützung für Bluetooth-Sockets fehlen; dann funktioniert die Art „Bluetooth-Adresse“ (iPhone, Watch, Android) nicht, nur die BLE-Arten.
- **Anmelden:** Seite auf Port 8122, Benutzername beliebig. Das Passwort steht unter `web.passwort` in `/root/Netzwerk-Core/apps/anwesenheit/daten/BT-Anwesenheit-MK1/config.json`.
- Der Web-Port wird vom Netzwerk-Core vorgegeben; eine Änderung in den Einstellungen der App wirkt nicht.

## Küchen-Dashboard und Python 3.13

- **Früher „Siemens-Dashboard“:** Nach dem Update des Netzwerk-Cores an der Kachel *Update* drücken. Geräte, Einstellungen und Verlauf im Ordner `daten` bleiben erhalten.
- **Alte Sicherungen:** Unter dem alten Namen angelegte Sicherungen (`siemens-daten-….zip`) lassen sich an der Kachel *Küchen-Dashboard* einspielen. Die interne Kennung bleibt `siemens`, daher heißen auch neue Sicherungen so.

Das Küchen-Dashboard braucht Python **3.13** (seine Bibliothek `home-disconnect` verlangt das). Der Netzwerk-Core nutzt ein vorhandenes Python 3.13 oder lädt beim Installieren des Dienstes selbst eines herunter (über das Werkzeug `uv`, nach `/root/Netzwerk-Core/py`, ohne das System-Python zu verändern). Dafür braucht das System Internetzugang zu PyPI und GitHub. Auf Ubuntu 25.04 und neuer ist Python 3.13 ohnehin vorhanden. Schlägt der Download fehl, steht im Installationsprotokoll der Grund. Auf dem Router (OpenWrt/musl, kein Compiler) gibt es für `pycryptodome` oft kein passendes Fertigpaket; dann versucht der Netzwerk-Core erst vorgefertigte musl-Pakete und nutzt sonst eine mitgelieferte reine Python-Variante für AES (etwas langsamer, für die Datenmengen des Dashboards unerheblich). Die Geräteschlüssel (ZIP aus dem Home Connect Profile Downloader) werden in den Einstellungen des Dienstes importiert und liegen im Ordner `daten` des Dienstes; sie sind in Sicherungen und beim Verschieben enthalten.

## Dienste auswählen (ab 2.0.0)

- **Es wird nichts mehr automatisch installiert.** Die Erstinstallation richtet nur Basis, Mosquitto und die Statusseite ein; bereits vorhandene Dienste auf dem OpenWrt-Router werden wie bisher übernommen. Wer das alte Verhalten möchte: `NC_INSTALL_APPS="bosch energie sentinel" sh netzwerk-core-install.sh` installiert die genannten Dienste gleich mit (IDs siehe `apps.conf`).
- **Nicht installierte Dienste** stehen in einem eingeklappten Bereich *Nicht installierte Dienste (N)* am Ende der Seite; dort mit *Installieren* einrichten. Oben stehen nur die installierten Dienste. *Alle aktualisieren* und Skript-Updates betreffen ausschließlich installierte Dienste.
![Nicht installierte Dienste, aufgeklappt](docs/nicht-installiert.png)

- **Stoppen / Starten:** Im Einstellungsfenster (⚙) hält *Stoppen* den Dienst an und schaltet den Autostart aus; die Kachel zeigt „gestoppt“. Gestoppte Dienste bleiben auch nach Updates und Neustarts des Rechners gestoppt, bis *Starten* gedrückt wird.
- **Logos:** Bringt ein Dienst ein eigenes Logo mit (`icon.svg`, `icon.png`, `favicon.ico` oder ein `<link rel="icon">` in der Startseite), ersetzt es automatisch das erzeugte Platzhalter-Logo – ohne Zutun, spätestens nach einem Update des Dienstes.
- **Rechner herunterfahren / neu starten:** Buttons *⏻ Rechner* oben rechts. Nur nutzbar, wenn ein Passwort gesetzt ist, und mit Rückfrage.

## Dienste auf ein anderes System verschieben (ab 2.0.0)

Läuft der Netzwerk-Core auf mehreren Systemen (ARM und Intel gemischt, OpenWrt oder Ubuntu, jeweils ab 2.0.0), lässt sich ein Dienst von einem auf ein anderes verschieben.

![Gekoppelte Systeme](docs/systeme.png)

1. **Koppeln:** Auf beiden Systemen ein Passwort setzen. Button *🔗 Systeme*: Dort steht der Kopplungscode des Systems. Auf dem anderen System IP, Port (Standard 8090) und diesen Code eintragen und *Koppeln* drücken; die Kopplung gilt danach in beide Richtungen. Der Code ist nur mit Passwort sichtbar.
2. **Verschieben:** Im Einstellungsfenster des Dienstes den Abschnitt *Auf anderes System verschieben* öffnen, Zielsystem wählen und bestätigen. Ablauf: Zielsystem prüfen → Dienst hier anhalten → Einstellungen und Daten (inkl. Bilder/Videos) packen → übertragen → auf dem Ziel aus GitHub installieren (passend zu ARM/Intel) und Daten einspielen → Dienst hier deinstallieren. Schlägt etwas vor der Übergabe fehl, startet der Dienst auf dem Ursprungssystem wieder. Auf dem Ursprungssystem bleibt ein Hinweis mit Link zum neuen Ort (*Eintrag entfernen* löscht ihn).
3. **Alte Adresse behalten (optional):** *Bisherige Adresse beibehalten* richtet auf dem Ursprungssystem eine TCP-Weiterleitung auf denselben Port(s) ein (beim Klingelbildschirm 8081–8083). Bookmarks und Verweise auf die alte IP funktionieren weiter; Dienst `nc-fwd-<id>`.

**Verknüpfungs-Ansicht:** Im Fenster *🔗 Systeme* zeigt der Abschnitt *Verknüpfungen* alle gekoppelten Server als Kästen, darin die Dienste (grün = läuft, grau = gestoppt, rot = antwortet nicht, violett = verschoben). Linien zeigen die Zusammenhänge: **türkis** = Systeme sind gekoppelt, **orange** = ein Dienst nutzt einen MQTT-Broker (gestrichelt, wenn der Broker außerhalb des Netzwerk-Core liegt), **violett gestrichelt** = Dienst wurde auf ein anderes System verschoben bzw. wird dorthin weitergeleitet. Fährt man mit der Maus über einen Dienst, werden nur seine Linien hervorgehoben. Die Broker-Adressen liest der Netzwerk-Core aus den JSON-Konfigdateien der Dienste (Felder unter `mqtt`/`broker`); „localhost“ zählt als Broker des jeweiligen Systems selbst.

![Verknüpfungs-Ansicht](docs/verknuepfungen.png)

**Beziehung nach dem Verschieben:** Ohne Weiterleitung ist der Dienst danach ein ganz normaler Dienst des Zielsystems – auf dem Ursprungssystem bleiben weder Kachel noch Hinweis oder Linie in der Verknüpfungs-Ansicht zurück, und auf dem Zielsystem gibt es keine Herkunftsmarkierung. Nur wenn *Bisherige Adresse beibehalten* aktiviert wurde, besteht eine Beziehung: Auf dem Ursprungssystem bleibt der Dienst sichtbar – mit gestricheltem violettem Rahmen und dem Hinweis *⇄ weitergeleitet an …*, samt Zieladresse und Datum. Dort gibt es *Öffnen*, *Eintrag entfernen* (löscht Hinweis und Weiterleitung) und *Hier installieren*. Auf dem Zielsystem trägt die Kachel den türkisen Hinweis *↩ übernommen von …* mit Herkunftssystem und dem Vermerk, dass dort eine Weiterleitung auf sie läuft. In der Verknüpfungs-Ansicht verbindet dann eine violette Linie beide.

![Ursprungssystem mit Weiterleitung](docs/weiterleitung-quelle.png)

![Zielsystem mit übernommenem Dienst](docs/weiterleitung-ziel.png)

Wichtig:
- Die Übertragung läuft unverschlüsselt im lokalen Netz (HTTP), abgesichert durch den Kopplungscode. Nur in vertrauenswürdigen Netzen verwenden.
- Das Ziel installiert den **aktuellen GitHub-Stand** des Dienstes; Einstellungen und Daten stammen vom Ursprung.
- „Aktuelle Werte“, die nur im MQTT-Broker liegen (retained Messages), gehören dem Broker und werden nicht mitgenommen; der Dienst veröffentlicht sie nach dem Start neu. Steht in einer Dienst-Einstellung `localhost` als Broker, zeigt sie auf dem Ziel auf dessen eigenen Broker.
- Belegt der Port auf dem Ziel schon ein anderer Dienst, wird er dort automatisch geändert.
- Sehr große Datenmengen (über 600 MB) werden ohne Medienordner übertragen.
- Sentinel hat eine eigene Update-Funktion; danach kann am Netzwerk-Core ein veraltetes Update-Badge stehen.

## Updates

- **Anwendungen:** Button *Update* im Einstellungsfenster der Kachel (⚙) bzw. *Alle aktualisieren* oben. Die Apps werden aus ihren GitHub-Repos neu geladen, Einstellungen und Daten bleiben erhalten. Das Badge *Update verfügbar* erscheint, sobald ein neuer Stand im Repo liegt.
- **Dieses Skript:** Button *Skript aktualisieren* lädt die neueste `netzwerk-core-install.sh` aus diesem Repo und führt sie im Update-Modus aus. Erneuert werden Hilfsskripte, Statusseite und App-Liste (eigene Einträge in `apps.conf` bleiben erhalten); neue Apps erscheinen im Bereich *Nicht installierte Dienste*. Netzwerk, Mosquitto und App-Daten bleiben unberührt. Bei einem Fehler erfolgt ein automatischer Rollback (Sicherung unter `/root/Netzwerk-Core/backup-core/`). Das Badge *Skript-Update … verfügbar* erscheint, wenn die Versionsnummer `NC_VERSION` auf GitHub höher ist.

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
