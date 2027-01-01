#!/bin/sh
# ============================================================================
#  Netzwerk-Core Installer v2.2.7 fuer GL.iNet Brume 2 (OpenWrt) und Ubuntu/Debian
#
#  Einmal per SSH ausfuehren:   sh netzwerk-core-install.sh
#  Ubuntu/Debian (als root):    sudo sh netzwerk-core-install.sh
#  Das Skript erkennt das System selbst: OpenWrt (opkg, procd) oder Linux mit
#  systemd (apt, systemd-Dienste). Auf Ubuntu entfaellt die Netzwerk-Umstellung.
#
#  Stellt den Router zuletzt auf "Netzwerkteilnehmer ohne Routing" um (LAN- und
#  WAN-Port in einer Bridge, IP per DHCP, DHCP-Server aus; per Statusseite oder
#  "sh /root/Netzwerk-Core/bin/nc-network.sh dhcp-on" wieder einschaltbar).
#  Mit  NC_SKIP_NETWORK=1 sh netzwerk-core-install.sh  wird die Umstellung ausgelassen.
#
#  Selbst-Update: Der Button "Skript aktualisieren" auf der Statusseite laedt die
#  neueste Version dieses Skripts aus GitHub (Scorch1262/Network-Core-MK1) und
#  fuehrt sie im Update-Modus (NC_SELF_UPDATE=1) aus: Hilfsskripte, Statusseite
#  und App-Liste werden erneuert, Netzwerk und App-Daten bleiben unberuehrt.
#
#  Installiert: nano, mosquitto, 19 Anwendungen aus GitHub (Scorch1262),
#  je Anwendung einen Autostart (procd bzw. systemd) und die Statusseite "Netzwerk-Core"
#  (Port 8090) mit Kacheln und Update-Buttons.
#  Schlaegt etwas wegen fehlendem Internet fehl, laeuft die Installation beim
#  naechsten Routerstart automatisch weiter (nc-firstrun).
# ============================================================================
BASE=/root/Netzwerk-Core

[ "$(id -u)" = "0" ] || { echo "Bitte als root ausfuehren (Ubuntu: sudo sh netzwerk-core-install.sh)."; exit 1; }

# System erkennen: OpenWrt (Brume 2) oder normales Linux mit systemd (Ubuntu/Debian)
if [ -f /etc/openwrt_release ]; then
    NC_OS=openwrt; INITD=/etc/init.d
else
    NC_OS=linux; INITD="$BASE/initd"
    command -v systemctl >/dev/null 2>&1 && command -v apt-get >/dev/null 2>&1 \
        || { echo "FEHLER: benoetigt OpenWrt oder ein Linux mit systemd und apt (Ubuntu/Debian)."; exit 1; }
fi
mkdir -p "$BASE/bin" "$BASE/apps" "$BASE/run" "$BASE/stopped"
if [ "$NC_OS" = linux ]; then mkdir -p "$INITD"; fi

# Kopie dieses Skripts behalten (Selbstheilung der Statusseite nach Stromausfall/Neustart)
if [ -f "$0" ] && [ "$0" != "$BASE/netzwerk-core-install.sh" ] && grep -q 'NC_SELF_UPDATE' "$0" 2>/dev/null; then
    cp -f "$0" "$BASE/netzwerk-core-install.sh" 2>/dev/null
fi

# Update-Modus (Selbst-Update): vorher Sicherung der Hilfsskripte fuer den Rollback
SELF_UPDATE=${NC_SELF_UPDATE:-0}
if [ "$SELF_UPDATE" = "1" ]; then
    rm -rf "$BASE/backup-core"; mkdir -p "$BASE/backup-core"
    cp -a "$BASE/bin" "$BASE/backup-core/bin" 2>/dev/null
    cp -a "$BASE/apps.conf" "$BASE/backup-core/apps.conf" 2>/dev/null
    cp -a "$BASE/shims" "$BASE/backup-core/shims" 2>/dev/null
fi

# ---------------------------------------------------------------------------
# App-Liste:  id|Name|Repo|Port|Startdatei|Unterordner|Umgebung|Beschreibung
# ---------------------------------------------------------------------------
cat > "$BASE/apps.conf.new" <<'NC_APPS_EOF'
# id|Name|GitHub-Repo (nur Name = Scorch1262/Name, sonst Besitzer/Name)|Port|Startdatei (auto = automatisch, @datei = eigener Installer des Repos)|Unterordner|Umgebungsvariablen|Beschreibung|Startargumente
flow|MQTT Flow-Planer|MQTT-Flow-Planer-MK1|8020|app.py|||MQTT-Ablaeufe als Blockschaltbild entwerfen
dashboard|MQTT-Dashboard|MQTT-Dashboard-MK4|5001|app.py|||Graphen, Status-Anzeigen, Schalter und Slider
makro|MQTT Makro-Zentrale|MQTT-Makro-Zentrale-MK1|8010|app.py|||MQTT-Makro-Ketten verwalten und ausfuehren
diagram|MQTT-Diagram|MQTT-Diagram-MK1|5000|main.py||DASHBOARD_HOST=0.0.0.0 DASHBOARD_PORT=5000 DASHBOARD_OPEN_BROWSER=0|Live-Mindmap aller MQTT-Topics
netzwerkplan|Netzwerkplaner|Netzwerkplaner-MK1|8086|app.py|||Netzwerkplanung und Dokumentation
rohrleitung|Rohrleitungsplan|Rohrleitungsplan-MK1|8087|app.py|||Rohrleitungsplan zeichnen und verwalten
kabelmanager|KabelManager|KabelManager-MK1|8088|app.py|||Kabel verwalten und dokumentieren
ablaufplan|Ablaufplan-Editor|AblaufplanEditor-MK1|8089|app.py|||Ablaufplaene erstellen (mit PDF-Export)
overwatch|OverWatch MK2|OverWatch-MK2|8094|main.py|||Lagekarte mit ADS-B, FLARM und Starlink|--no-sms
bambu|Drucker-Dashboard|BambuLab-MQTT-Dashboard-MK6|8000|app.py|||Bambu Lab / Ultimaker / OctoPrint / Formlabs
outfit|Wetter-Outfit|Wetter-Outfit-Dashboard-MK1|8095|app.py|||Outfit-Vorschlaege nach Wetter und Aktivitaet
matter|Matter-MQTT-Bridge|Matter-MQTT-Bridge-MK1|8098|app.py|||Matter-Sensoren (Apple Home) ueber einen Matter Server auf Webseite und MQTT
hmip|HmIP-MQTT-Bridge|HmIP-MQTT-Bridge-MK1|8099|app.py|||Homematic-IP-Sensoren (Access Point) auf Webseite und MQTT
solar|Huawei-Solar-Dashboard|Huawei-Solar-Dashboard-MK1|8093|app.py|||Huawei-Wechselrichter und Akkus: Webseite und MQTT
bosch|Bosch-WP-Dashboard|Bosch-WP-Dashboard-MK1|8084|app.py|||Bosch-Waermepumpe (Connect-Key K40RF) auf Webseite und MQTT
energie|Energie-Dashboard|Energie-Dashboard-MK2|8100|app.py|||Energie: Waermepumpe, Solar und Stromzaehler auf Webseite und MQTT
siemens|Küchen-Dashboard|Kuechen-Dashboard-MK1|8105|app.py|||Siemens-Geschirrspueler, Induktionskochfeld und Xiaomi-Fritteuse lokal (braucht Python 3.13)|--port 8105 --host 0.0.0.0 --kein-browser
wallbox|Huawei-Wallbox-Dashboard|Huawei-Wallbox-Dashboard-MK1|8106|app.py|||Huawei-Wallbox (11 kW) auf Webseite und MQTT auslesen
skoda|Skoda-Dashboard|Skoda-Dashboard-MK1|8110|app.py|||Skoda (z. B. Epiq): Fahrzeugdaten ueber die MySkoda-API auf Webseite und MQTT|--port 8110 --host 0.0.0.0 --kein-browser
cupra|Cupra-Dashboard|Cupra-Dashboard-MK1|8112|app.py|||Cupra (z. B. Raval): Fahrzeugdaten ueber das EU-Data-Act-Portal auf Webseite und MQTT|--port 8112 --host 0.0.0.0 --kein-browser
nas|NAS-Dashboard|NAS-Dashboard-MK1|8120|app.py|||Ordner von Datenlaufwerken im Netzwerk freigeben (WebDAV Port 8121; Erstkennwort in /root/Netzwerk-Core/nas-kennwort.txt)|--port 8120 --dateiport 8121 --host 0.0.0.0 --kein-browser
anwesenheit|BT-Anwesenheit|BT-Anwesenheit-MK1|8122|app.py||XDG_CONFIG_HOME=/root/Netzwerk-Core/apps/anwesenheit/daten|Bluetooth-Anwesenheit per MQTT (braucht Bluetooth-Adapter; Passwort in apps/anwesenheit/daten/BT-Anwesenheit-MK1/config.json)|--port 8122 --kein-browser
sysmon|System-Monitor MQTT|System-Monitor-MQTT-MK1|8096|main.py|||Systemwerte (CPU, RAM, Temperaturen, Lueftung) des Routers per MQTT senden|--service
kachel|MQTT Kachel-Dashboard|MQTT-Kachel-Dashboard-MK1|8085|app.py|||MQTT-Topics als Kacheln mit Symbolen und Schwellwerten|
klingel|Klingelbildschirm|MQTT-Klingelbildschirm-MK3|8081|@install.sh|||Klingel-Dashboard mit Kamerabild und Tueroeffner (Einrichtung: Port 8083)|
sentinel|Sentinel MK2|Sentinel-MK2|8101|app.py|||Bewegungserkennung und Videoaufnahme fuer RTSP-Kameras (braucht numpy und ffmpeg)|--port 8101 --host 0.0.0.0
chat|Netzwerk-Chat|Netzwerk-Chat-MK1|8092|netzwerk_chat.py|||Chat fuer alle Teilnehmer im Netzwerk|--port 8092 --host 0.0.0.0
homekit|HomeKit2MQTT|hobbyquaker/homekit2mqtt|51888|index.js|||HomeKit-Bridge fuer MQTT (Login: homekit + Pincode, siehe data/homekit/pincode)|-u mqtt://127.0.0.1 -s /root/Netzwerk-Core/data/homekit -m /root/Netzwerk-Core/data/homekit/map.json -p 51826 -w 51888 -b Netzwerk-Core -c $(cat /root/Netzwerk-Core/data/homekit/pincode) -a $(cat /root/Netzwerk-Core/data/homekit/username)
NC_APPS_EOF

# Vorhandene App-Liste mit der neuen zusammenfuehren: neue Liste gewinnt,
# eigene (selbst ergaenzte) Zeilen mit unbekannter ID bleiben erhalten.
if [ -f "$BASE/apps.conf" ]; then
    cp "$BASE/apps.conf" "$BASE/apps.conf.bak"
    cp "$BASE/apps.conf.new" "$BASE/apps.conf.merged"
    grep -v -E '^[[:space:]]*(#|$)' "$BASE/apps.conf" | while IFS= read -r l; do
        id=${l%%|*}
        grep -q "^$id|" "$BASE/apps.conf.new" || echo "$l" >> "$BASE/apps.conf.merged"
    done
    mv -f "$BASE/apps.conf.merged" "$BASE/apps.conf"
    rm -f "$BASE/apps.conf.new"
else
    mv -f "$BASE/apps.conf.new" "$BASE/apps.conf"
fi

# ---------------------------------------------------------------------------
# Gemeinsame Shell-Funktionen (Installation + Update einer Anwendung)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-lib.sh" <<'NC_LIB_EOF'
#!/bin/sh
BASE=/root/Netzwerk-Core
OWNER=Scorch1262
CONF="$BASE/apps.conf"

# System: OpenWrt (procd, opkg) oder Linux mit systemd (Ubuntu/Debian, apt)
if [ -f /etc/openwrt_release ]; then
    NC_OS=openwrt; INITD=/etc/init.d
else
    NC_OS=linux; INITD="$BASE/initd"
    export PIP_BREAK_SYSTEM_PACKAGES=1 DEBIAN_FRONTEND=noninteractive
fi

log() { echo "[$(date '+%F %T')] $*"; }

# Prozessliste (pid zuerst), offene TCP-Ports, Dienstprotokoll
nc_ps() { if [ "$NC_OS" = openwrt ]; then ps 2>/dev/null; else ps -eo pid,args 2>/dev/null; fi; }
nc_listen() { if [ "$NC_OS" = openwrt ]; then netstat -lnt 2>/dev/null; else ss -lnt 2>/dev/null; fi; }
nc_logs() {   # id: letzte Protokollzeilen des Dienstes nc-<id>
    if [ "$NC_OS" = openwrt ]; then logread 2>/dev/null | grep -F "nc-$1" | tail -n 8
    else journalctl -t "nc-$1" -n 8 --no-pager -o cat 2>/dev/null; fi
}

# Linux: Dienst wie unter OpenWrt per "$INITD/<name> start|stop|restart|enable|disable" bedienen
nc_wrapper() {   # name
    mkdir -p "$INITD"
    cat > "$INITD/$1" <<'NC_WRAP_EOF'
#!/bin/sh
u="$(basename "$0").service"
case "$1" in
    start|stop|restart|enable|disable) systemctl "$1" "$u" >/dev/null 2>&1 ;;
    reload) systemctl restart "$u" >/dev/null 2>&1 ;;
    status) systemctl is-active "$u" ;;
esac
NC_WRAP_EOF
    chmod +x "$INITD/$1"
}
nc_unit_write() {   # name beschreibung startbefehl [weitere [Service]-Zeilen]
    cat > "/etc/systemd/system/$1.service" <<NC_UNIT_EOF
[Unit]
Description=$2
After=network-online.target mosquitto.service
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
ExecStart=$3
Restart=always
RestartSec=5
SyslogIdentifier=$1
$4

[Install]
WantedBy=multi-user.target
NC_UNIT_EOF
    nc_wrapper "$1"
    systemctl daemon-reload >/dev/null 2>&1
}
nc_unit_rm() {   # name (nur Linux)
    _n="${1:?}"
    systemctl disable --now "$_n.service" >/dev/null 2>&1
    rm -f "/etc/systemd/system/$_n.service"
    rm -f "${INITD:?}/$_n"
    systemctl daemon-reload >/dev/null 2>&1
}
nc_fw_open() {   # port: nur wenn die Ubuntu-Firewall (ufw) aktiv ist
    [ "$NC_OS" = linux ] && command -v ufw >/dev/null 2>&1 \
        && ufw status 2>/dev/null | grep -q '^Status: active' \
        && ufw allow "$1/tcp" >/dev/null 2>&1 && log "  Firewall (ufw): Port $1 freigegeben"
    return 0
}
nc_pkgs_linux() {   # Pakete fuer Ubuntu/Debian
    n=0
    until apt-get update -y; do
        n=$((n+1)); [ $n -ge 5 ] && { log "apt-get update fehlgeschlagen"; return 1; }
        sleep 10
    done
    apt-get install -y nano curl ca-certificates python3 python3-pip iproute2 procps mosquitto mosquitto-clients \
        || log "WARNUNG: nicht alle Pakete installierbar"
    command -v python3 >/dev/null || { log "FEHLER: python3 fehlt"; return 1; }
    command -v curl >/dev/null || { log "FEHLER: curl fehlt"; return 1; }
    return 0
}
nc_mosquitto_linux() {   # Broker im Netzwerk erreichbar machen (wie auf dem Brume)
    mkdir -p /etc/mosquitto/conf.d
    cat > /etc/mosquitto/conf.d/netzwerk-core.conf <<MQ_EOF
listener 1883 0.0.0.0
allow_anonymous true
MQ_EOF
    nc_wrapper mosquitto
    systemctl enable mosquitto >/dev/null 2>&1
    systemctl restart mosquitto >/dev/null 2>&1
    nc_fw_open 1883
}

# Datei nur kopieren, wenn das Ziel sie noch nicht hat (BusyBox-cp kennt kein "-n")
cp_n() {   # quelle zielordner
    [ -e "$2/$(basename "$1")" ] || cp "$1" "$2/"
}

# curl mit optionalem GitHub-Token (Datei $BASE/github_token, fuer private Repos)
gh_curl() {
    if [ -r "$BASE/github_token" ]; then
        curl -fsSL --retry 3 --connect-timeout 15 \
            -H "Authorization: token $(tr -d ' \r\n' < "$BASE/github_token")" "$@"
    else
        curl -fsSL --retry 3 --connect-timeout 15 "$@"
    fi
}

app_ids()   { grep -v -E '^[[:space:]]*(#|$)' "$CONF" | cut -d'|' -f1; }
app_field() {
    # uebernommene Dienste laufen evtl. auf einem anderen Port als im Katalog
    if [ "$2" = 4 ] && [ -s "$BASE/adopted/$1.port" ]; then cat "$BASE/adopted/$1.port"; return; fi
    grep "^$1|" "$CONF" | head -n1 | cut -d'|' -f"$2"
}

# Entfernte Dienste (werden bei "Alle aktualisieren" / Neuinstallation uebersprungen)
is_removed() { grep -qx "$1" "$BASE/removed.list" 2>/dev/null; }
mark_removed() { is_removed "$1" || echo "$1" >> "$BASE/removed.list"; }
unmark_removed() {
    [ -f "$BASE/removed.list" ] || return 0
    grep -vx "$1" "$BASE/removed.list" > "$BASE/removed.list.t"; mv -f "$BASE/removed.list.t" "$BASE/removed.list"
}
active_ids() { for _i in $(app_ids); do is_removed "$_i" || echo "$_i"; done; }
installed_ids() { for _i in $(app_ids); do [ -f "$BASE/apps/$_i/.nc_ok" ] && echo "$_i"; done; }

# Gestoppte Dienste (ueber die Statusseite angehalten): bleiben auch nach Update und Neustart aus
is_stopped() { [ -f "$BASE/stopped/$1" ]; }

# Systempakete, die eine Anwendung zusaetzlich zu den Python-Paketen braucht
sys_pkgs() {   # id
    case "$1" in
        sentinel) if [ "$NC_OS" = openwrt ]; then want="python3-numpy python3-sqlite3 ffmpeg ffprobe"; else want="python3-numpy ffmpeg"; fi ;;
        anwesenheit) if [ "$NC_OS" = openwrt ]; then want="bluez-daemon kmod-bluetooth"; else want="bluez"; fi ;;
        *) return 0 ;;
    esac
    miss=""
    for _p in $want; do
        if [ "$NC_OS" = openwrt ]; then opkg list-installed 2>/dev/null | grep -q "^$_p " || miss="$miss $_p"
        else dpkg -s "$_p" >/dev/null 2>&1 || miss="$miss $_p"; fi
    done
    [ -n "$miss" ] || return 0
    log "Installiere Systempakete:$miss"
    if [ "$NC_OS" = openwrt ]; then
        opkg update >/dev/null 2>&1
        for _p in $miss; do opkg install "$_p" >/dev/null 2>&1 || log "  WARNUNG: $_p nicht installierbar"; done
    else
        apt-get install -y --no-install-recommends $miss >/dev/null 2>&1 || log "  WARNUNG: nicht alle Pakete installierbar ($miss)"
    fi
    return 0
}

# Port in einer config.json ("server.port") setzen; gibt "changed" aus, wenn etwas geaendert wurde
set_json_port() {   # datei port
    [ -f "$1" ] || return 0
    python3 - "$1" "$2" <<'NC_PYPORT_EOF'
import json, re, sys
f, p = sys.argv[1], int(sys.argv[2])
raw = open(f, "rb").read().decode("utf-8-sig", "replace")   # auch Dateien mit BOM (Windows-Editor)
try:
    d = json.loads(raw)
    s = d.setdefault("server", {})
    if s.get("port") == p:
        sys.exit(0)
    s["port"] = p
    out = json.dumps(d, indent=2, ensure_ascii=False)
except Exception:
    # kein gueltiges JSON: Port im Textbereich "server" per Textersetzung setzen
    m = re.search(r'("server"\s*:\s*\{[^}]*?"port"\s*:\s*)(\d+)', raw, re.S)
    if not m:
        print("error"); sys.exit(0)
    if int(m.group(2)) == p:
        sys.exit(0)
    out = raw[:m.start(2)] + str(p) + raw[m.end(2):]
open(f, "w", encoding="utf-8").write(out)
print("changed")
NC_PYPORT_EOF
}

# Das Router-Python (OpenWrt) hat nicht alle Standardmodule, z. B. kein "webbrowser".
# Fehlt es, kommt ein Mini-Ersatz nach $BASE/pyshims (wird per PYTHONPATH eingebunden).
ensure_pyshims() {
    mkdir -p "$BASE/pyshims"
    if python3 -c 'import webbrowser' 2>/dev/null && [ ! -f "$BASE/pyshims/.webbrowser_stub" ]; then
        return 0
    fi
    if python3 -c 'import webbrowser' 2>/dev/null; then rm -f "$BASE/pyshims/webbrowser.py" "$BASE/pyshims/.webbrowser_stub"; return 0; fi
    cat > "$BASE/pyshims/webbrowser.py" <<'NC_WB_EOF'
"""Minimaler Ersatz fuer das fehlende Modul webbrowser (Netzwerk-Core, kein Browser auf dem Router)."""
class Error(Exception):
    pass

def open(url, new=0, autoraise=True):
    return False

open_new = open_new_tab = open

def get(using=None):
    raise Error("kein Browser verfuegbar")

def register(*args, **kwargs):
    return None
NC_WB_EOF
    touch "$BASE/pyshims/.webbrowser_stub"
}

# Port in einer config.yaml ("server:" -> "port:") setzen; gibt "changed" / "error" aus
set_yaml_port() {   # datei port
    [ -f "$1" ] || return 0
    python3 - "$1" "$2" <<'NC_PYYAML_EOF'
import re, sys
f, p = sys.argv[1], int(sys.argv[2])
raw = open(f, "rb").read().decode("utf-8-sig", "replace")
lines = raw.split("\n")
inside = False
for i, l in enumerate(lines):
    if re.match(r"^server:\s*(#.*)?$", l.rstrip("\r")):
        inside = True
        continue
    if inside:
        if l.strip() and not l[0].isspace() and not l.lstrip().startswith("#"):
            break
        m = re.match(r"^(\s+port:\s*)(\d+)(.*)$", l.rstrip("\r"))
        if m:
            if int(m.group(2)) == p:
                sys.exit(0)
            lines[i] = m.group(1) + str(p) + m.group(3) + ("\r" if l.endswith("\r") else "")
            open(f, "w", encoding="utf-8").write("\n".join(lines))
            print("changed")
            sys.exit(0)
print("error")
NC_PYYAML_EOF
}

# Anwendungen, deren Web-Port in einer Konfigurationsdatei steht (nicht per Argument)
PORT_CFG_IDS="netzwerkplan rohrleitung kabelmanager ablaufplan overwatch sysmon solar bosch energie wallbox"
# Port in System-Monitor-MQTT-MK1.json ("web.port") setzen; Datei wird bei Bedarf angelegt (Standardport 8095 ist belegt)
set_sysmon_port() {   # datei port
    python3 - "$1" "$2" <<'NC_PYSYSMON_EOF'
import json, os, sys
p, port = sys.argv[1], int(sys.argv[2])
try:
    j = json.load(open(p, encoding="utf-8-sig")) if os.path.exists(p) else {}
    if not isinstance(j, dict):
        raise ValueError
except Exception:
    print("error"); sys.exit(0)
w = j.get("web")
if not isinstance(w, dict):
    w = j["web"] = {}
if w.get("port") == port:
    sys.exit(0)
w["port"] = port
tmp = p + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(j, f, indent=2, ensure_ascii=False)
os.replace(tmp, p)
print("changed")
NC_PYSYSMON_EOF
}

set_app_port() {   # id workdir port
    case "$1" in
        sysmon) set_sysmon_port "$2/System-Monitor-MQTT-MK1.json" "$3" ;;
        solar|bosch|energie|wallbox) set_sysmon_port "$2/config.json" "$3" ;;
        netzwerkplan|rohrleitung|kabelmanager|ablaufplan) set_json_port "$2/config.json" "$3" ;;
        overwatch) set_yaml_port "$2/config.yaml" "$3" ;;
    esac
}

repo_path() { case "$1" in */*) echo "$1" ;; *) echo "$OWNER/$1" ;; esac; }

remote_sha() {
    for br in main master; do
        s=$(gh_curl -H "Accept: application/vnd.github.sha" \
            "https://api.github.com/repos/$(repo_path "$1")/commits/$br" 2>/dev/null | head -c 40)
        case "$s" in
            [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*) echo "$s"; return 0 ;;
        esac
    done
    return 1
}

fetch_repo() {   # repo tmpdir
    for br in main master; do
        if gh_curl -o "$2/src.tgz" "https://codeload.github.com/$(repo_path "$1")/tar.gz/refs/heads/$br"; then
            mkdir -p "$2/x" && tar -xzf "$2/src.tgz" -C "$2/x" && return 0
        fi
    done
    return 1
}

# Dateien, die beim Update NICHT ueberschrieben werden (Nutzerdaten)
is_preserved() {
    case "$1" in
        System-Monitor-MQTT-MK1.json|*/System-Monitor-MQTT-MK1.json|config.json|*/config.json|config.ini|*/config.ini|markers.json|*/markers.json|config.yaml|*/config.yaml|*.mbtiles) return 0 ;;
        *.db|*.sqlite|*.sqlite3) return 0 ;;
        data/*|*/data/*|daten/*|*/daten/*|uploads/*|*/uploads/*) return 0 ;;
        print_history/*|*/print_history/*) return 0 ;;
    esac
    return 1
}

# Dateien, die auf dem Router nicht gebraucht werden (Windows/Mac-Builds)
is_skipped() {
    case "$1" in
        .github/*|Release/*|"Programme (exe)"/*|packaging/*|*/Entwürfe/*|*/build/*|offline_build_kit/*|brume2/*) return 0 ;;
        *.exe|*.zip|.DS_Store|*/.DS_Store|*.spec) return 0 ;;
    esac
    return 1
}

# Liegt der Code in versionierten Ordnern (z. B. "Programme (py)/V1.9"), den hoechsten nehmen
pick_workdir() {
    ls "$1"/*.py >/dev/null 2>&1 && { echo "$1"; return; }
    v=$(ls -d "$1"/V[0-9]* 2>/dev/null | sort -V 2>/dev/null | tail -n1)
    [ -n "$v" ] || v=$(ls -d "$1"/V[0-9]* 2>/dev/null | sort | tail -n1)
    if [ -n "$v" ]; then echo "$v"; else echo "$1"; fi
}

resolve_entry() {   # workdir entry
    if [ -n "$2" ] && [ "$2" != "auto" ] && [ -f "$1/$2" ]; then echo "$2"; return; fi
    for c in app.py main.py server.py; do
        [ -f "$1/$c" ] && { echo "$c"; return; }
    done
    best=""
    for f in "$1"/*.py; do
        [ -f "$f" ] || continue
        grep -q -E '\.run\(' "$f" && best=$(basename "$f")
    done
    echo "$best"
}

# Python-Abhaengigkeiten je Anwendung isoliert in .pylibs
# Manche Dienste brauchen ein neueres Python als das System (z. B. Küchen-Dashboard: 3.13)
find_py313() {
    for _c in python3.14 python3.13 python3 "$BASE"/py/cpython-3.1[3-9]*/bin/python3; do
        _p=$(command -v "$_c" 2>/dev/null || ls "$_c" 2>/dev/null | head -1)
        [ -n "$_p" ] || continue
        if "$_p" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 13) else 1)' 2>/dev/null; then PY313=$_p; return 0; fi
    done
    return 1
}
ensure_py313() {
    find_py313 && return 0
    log "Dieser Dienst braucht Python 3.13 (System: $(python3 -V 2>&1)) - lade es herunter ..."
    mkdir -p "$BASE/py" "$BASE/uvtool"
    if python3 -m pip install --no-cache-dir --disable-pip-version-check --target "$BASE/uvtool" uv >/dev/null 2>&1 \
       && [ -x "$BASE/uvtool/bin/uv" ]; then
        UV_PYTHON_INSTALL_DIR="$BASE/py" UV_CACHE_DIR="$BASE/uvcache" "$BASE/uvtool/bin/uv" python install 3.13 >/dev/null 2>&1 \
            || log "  WARNUNG: Download von Python 3.13 fehlgeschlagen"
        rm -rf "$BASE/uvcache"
    else
        log "  WARNUNG: Hilfsprogramm uv nicht installierbar"
    fi
    find_py313 && { log "  Python 3.13 bereit: $PY313"; return 0; }
    log "FEHLER: Python 3.13 nicht verfuegbar. Auf Ubuntu: sudo apt install python3.13 (oder Ubuntu 25.04+), danach erneut installieren."
    return 1
}

# Vorgefertigte musl-Pakete erzwingen (pip erkennt die Router-musl-Version oft nicht passend; kein Compiler vorhanden)
nc_pip_musl() {
    ls /lib/ld-musl-* >/dev/null 2>&1 || return 1
    _a=$(uname -m)
    log "  Versuche vorgefertigte musl-Pakete ($_a) ..."
    $PYBIN -m pip install --no-cache-dir --disable-pip-version-check --upgrade --target "$appdir/.pylibs" --no-deps \
        --only-binary=:all: --python-version 3.13 --implementation cp \
        --platform "musllinux_1_1_$_a" --platform "musllinux_1_2_$_a" -r "$tmp/req.txt" >/dev/null 2>&1
}

python_deps() {
    PYBIN=python3
    if [ "$id" = siemens ]; then ensure_py313 || return 1; PYBIN=$PY313; fi
    reqsrc="$workdir/requirements.txt"; [ -f "$reqsrc" ] || reqsrc="$appdir/requirements.txt"
    if [ -f "$reqsrc" ]; then
        grep -v -i -E '^[[:space:]]*(pyinstaller|#|$)' "$reqsrc" > "$tmp/req.txt"
    elif [ -f "$workdir/Python.txt" ]; then
        # Zeilen wie "py -3.11 -m pip install flask==3.0" -> "flask==3.0"
        tr -d '\r' < "$workdir/Python.txt" | sed -n 's/.*pip install //p' | grep -v -i pyinstaller > "$tmp/req.txt"
    else
        : > "$tmp/req.txt"
        grep -q -E '^[[:space:]]*(import|from)[[:space:]]+flask' "$workdir"/*.py 2>/dev/null && echo flask >> "$tmp/req.txt"
        grep -q -E '^[[:space:]]*(import|from)[[:space:]]+paho' "$workdir"/*.py 2>/dev/null && echo paho-mqtt >> "$tmp/req.txt"
    fi
    [ "$id" = "sysmon" ] && : > "$tmp/req.txt"    # requirements.txt gilt nur fuer Windows; unter Linux reicht python3
    [ "$id" = "sentinel" ] && python3 -c "import numpy" 2>/dev/null && : > "$tmp/req.txt"   # numpy kommt vom System
    # NAS: zwei feste Unterpakete verlangen Python 3.10 - darunter waehlt pip passende selbst
    if [ "$id" = nas ] && ! $PYBIN -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
        grep -v -i -E '^(jaraco|more-itertools)' "$tmp/req.txt" > "$tmp/req.nas"; mv -f "$tmp/req.nas" "$tmp/req.txt"
    fi
    # Anwesenheit: bleak 3.x braucht Python 3.10; dbus-fast ohne C-Compiler als reines Python bauen
    if [ "$id" = anwesenheit ]; then
        export SKIP_CYTHON=1
        if ! $PYBIN -c 'import sys; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
            sed 's/^bleak==.*/bleak/' "$tmp/req.txt" > "$tmp/req.bt"; mv -f "$tmp/req.bt" "$tmp/req.txt"
        fi
    fi
    if ! grep -q '[^[:space:]]' "$tmp/req.txt"; then
        mkdir -p "$appdir/.pylibs"     # nur Standardbibliothek noetig
        echo none > "$appdir/.nc_req"
    fi
    sum=$(md5sum "$tmp/req.txt" | cut -d' ' -f1)
    if grep -q '[^[:space:]]' "$tmp/req.txt" && { [ "$sum" != "$(cat "$appdir/.nc_req" 2>/dev/null)" ] || [ ! -d "$appdir/.pylibs" ]; }; then
        log "Installiere Python-Pakete ..."
        if $PYBIN -m pip install --no-cache-dir --disable-pip-version-check --upgrade \
              --only-binary=pillow,numpy,scipy,pandas,lxml,cryptography,pycryptodome --target "$appdir/.pylibs" -r "$tmp/req.txt" \
           || { [ "$PYBIN" != python3 ] && nc_pip_musl; }; then
            echo "$sum" > "$appdir/.nc_req"
        else
            # Gesamtinstallation scheitert oft an Paketen, die sich auf dem Router nicht bauen lassen
            # (z. B. Pillow). Dann: Pakete einzeln, schwere Zusatzpakete werden uebersprungen.
            log "Gesamtinstallation fehlgeschlagen - installiere Pakete einzeln (ohne nicht baubare Zusatzpakete) ..."
            out=$($PYBIN "$BASE/bin/nc-pipdeps.py" "$appdir/.pylibs" "$tmp/req.txt" 2>&1); rc=$?
            echo "$out" | while IFS= read -r l; do log "  $l"; done
            skipped=$(echo "$out" | sed -n 's/^SKIPPED //p' | tr '\n' ' ')
            if echo " $skipped" | grep -q ' pillow '; then
                if [ "$NC_OS" = openwrt ]; then
                    opkg install python3-pillow >/dev/null 2>&1 && log "  python3-pillow per opkg installiert"
                else
                    apt-get install -y python3-pil >/dev/null 2>&1 && log "  python3-pil per apt installiert"
                fi
            fi
            if [ $rc -ne 0 ]; then log "FEHLER: erforderliche Pakete fehlen (siehe oben)"; return 1; fi
            skipped=$(echo " $skipped" | sed 's/ pycryptodome//g')    # wird unten ersetzt (reine Python-Variante)
            [ -n "$(echo $skipped)" ] && log "HINWEIS: optionale Pakete fehlen: $skipped- betrifft nur Funktionen, die sie brauchen (z. B. PDF mit Bildern)"
            echo "$sum" > "$appdir/.nc_req"
        fi
    fi
    # pycryptodome nicht lauffaehig (kein Wheel, kein Compiler)? Dann reine Python-Variante (nur AES + Random)
    if grep -qi '^pycryptodome' "$tmp/req.txt" 2>/dev/null \
       && ! PYTHONPATH="$appdir/.pylibs" $PYBIN -c 'from Crypto.Cipher import AES; from Crypto.Random import get_random_bytes; from Crypto.Util.Padding import pad; AES.new(b"0"*16, AES.MODE_CBC, b"0"*16).encrypt(b"0"*16)' 2>/dev/null; then
        $PYBIN "$BASE/bin/nc-aesshim.py" "$appdir/.pylibs" >/dev/null 2>&1 \
            && log "HINWEIS: pycryptodome nicht installierbar - verwende die reine Python-Variante (AES, etwas langsamer)"
    fi
    interp=/usr/bin/python3
    [ "$PYBIN" = python3 ] || interp=$PYBIN
    return 0
}

# Node.js-Anwendungen: node/npm per opkg, Pakete per npm. Native Module (kein C-Compiler
# auf dem Router) werden durch die JavaScript-Ersatzmodule in $BASE/shims ersetzt.
node_deps() {
    if ! command -v node >/dev/null 2>&1 || ! command -v npm >/dev/null 2>&1; then
        if [ "$NC_OS" = openwrt ]; then
            log "Installiere Node.js (opkg: node, node-npm) ..."
            opkg update >/dev/null 2>&1
            opkg install node node-npm || { log "FEHLER: Pakete node/node-npm sind nicht installierbar"; return 1; }
        else
            log "Installiere Node.js (apt: nodejs, npm) ..."
            apt-get install -y nodejs npm || { log "FEHLER: Pakete nodejs/npm sind nicht installierbar"; return 1; }
        fi
    fi
    command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1 || { log "FEHLER: node/npm fehlt"; return 1; }
    log "Node.js $(node -v), npm $(npm -v)"
    sum=$(md5sum "$workdir/package.json" 2>/dev/null | cut -d' ' -f1)
    if [ "$sum" != "$(cat "$appdir/.nc_req" 2>/dev/null)" ] || [ ! -d "$workdir/node_modules" ]; then
        log "Installiere Node-Pakete (npm, das dauert einige Minuten) ..."
        if ! (cd "$workdir" && npm install --production --ignore-scripts --no-audit --no-fund --no-progress \
                  --cache "$tmp/npmcache" tweetnacl@1.0.3); then
            log "FEHLER: npm install fehlgeschlagen"; return 1
        fi
        echo "$sum" > "$appdir/.nc_req"
    fi
    # Ersatzmodule fuer native Pakete immer (erneut) einspielen
    for sd in "$BASE"/shims/*/; do
        m=$(basename "$sd")
        find "$workdir/node_modules" -type d -name "$m" 2>/dev/null | while read -r t; do
            rm -rf "$t"; cp -r "$sd" "$t"; log "JavaScript-Ersatz fuer natives Modul $m eingespielt"
        done
    done
    interp=$(command -v node)
    return 0
}

# HomeKit2MQTT: Pincode, Bridge-Kennung und Mapping-Datei einmalig anlegen (ausserhalb des Programmordners)
init_homekit() {
    d="$BASE/data/homekit"; mkdir -p "$d"
    [ -f "$d/map.json" ] || echo '{}' > "$d/map.json"
    if [ ! -s "$d/pincode" ]; then
        i=0
        while [ $i -lt 30 ]; do
            i=$((i+1)); n=$(tr -dc '0-9' < /dev/urandom | head -c 8)
            [ ${#n} -eq 8 ] || continue
            case "$n" in 00000000|11111111|22222222|33333333|44444444|55555555|66666666|77777777|88888888|99999999|12345678|87654321) continue ;; esac
            echo "$(echo "$n" | cut -c1-3)-$(echo "$n" | cut -c4-5)-$(echo "$n" | cut -c6-8)" > "$d/pincode"; break
        done
        [ -s "$d/pincode" ] || echo "482-17-306" > "$d/pincode"
    fi
    if [ ! -s "$d/username" ]; then
        echo "CC:22:3D:$(tr -dc 'A-F0-9' < /dev/urandom | head -c 6 | sed 's/\(..\)\(..\)\(..\)/\1:\2:\3/')" > "$d/username"
    fi
    chmod 600 "$d/pincode"
    log "HomeKit-Pincode: $(cat "$d/pincode")   (Datei: $d/pincode, Web-UI-Login: homekit / Pincode)"
}

# Bereits vorhandene Installation (ohne Netzwerk-Core eingerichtet) uebernehmen: Ordner und
# Einstellungen bleiben unveraendert am bisherigen Ort, die Kachel wird damit verknuepft.
adopt_app() {   # id  -> 0 = uebernommen
    id="$1"; appdir="$BASE/apps/$id"
    [ "$NC_OS" = openwrt ] || return 1     # Uebernahme alter Dienste nur auf dem Brume
    [ -f "$appdir/.nc_ok" ] && return 1
    # verschobene Dienste (Weiterleitung aktiv) nie als "vorhandenen Dienst" uebernehmen
    [ -f "$BASE/moved/$id.json" ] && return 1
    [ -e "$INITD/nc-fwd-$id" ] && return 1
    if [ -e "$appdir" ] && [ ! -L "$appdir" ] && [ -n "$(ls -A "$appdir" 2>/dev/null)" ]; then return 1; fi
    [ -f "$BASE/bin/nc-adopt.py" ] || return 1
    res=$(python3 "$BASE/bin/nc-adopt.py" "$id" "$(app_field "$id" 3)" "$(app_field "$id" 5)" \
          "$(grep "^$id|" "$CONF" | head -n1 | cut -d'|' -f4)" "$(app_field "$id" 6)" 2>/dev/null) || return 1
    dir=$(echo "$res" | sed -n 's/^DIR=//p' | head -n1)
    wd=$(echo "$res" | sed -n 's/^WORKDIR=//p' | head -n1)
    nport=$(echo "$res" | sed -n 's/^PORT=//p' | head -n1)
    svcs=$(echo "$res" | sed -n 's/^SVC=//p')
    [ -n "$dir" ] || [ -n "$svcs" ] || return 1
    mkdir -p "$BASE/adopted"
    if [ -n "$dir" ]; then
        rmdir "$appdir" 2>/dev/null; rm -f "$appdir" 2>/dev/null
        ln -s "$dir" "$appdir" || return 1
    else
        mkdir -p "$appdir"
    fi
    echo "$dir" > "$BASE/adopted/$id.dir"
    echo "$svcs" | sed '/^$/d' > "$BASE/adopted/$id.svc"
    if [ -n "$nport" ]; then echo "$nport" > "$BASE/adopted/$id.port"; else rm -f "$BASE/adopted/$id.port"; fi
    echo "$(app_field "$id" 3)" > "$appdir/.nc_repo"
    if [ -n "$wd" ]; then
        case "$wd" in
            "$dir") echo "$appdir" > "$appdir/.nc_workdir" ;;
            "$dir"/*) echo "$appdir${wd#$dir}" > "$appdir/.nc_workdir" ;;
            *) echo "$wd" > "$appdir/.nc_workdir" ;;
        esac
    fi
    echo adopted > "$appdir/.nc_sha"
    touch "$appdir/.nc_ok"
    unmark_removed "$id"
    log "=== $(app_field "$id" 2): vorhandene Installation uebernommen ==="
    [ -n "$dir" ] && log "  Ordner:  $dir (bleibt unveraendert an diesem Ort)"
    [ -n "$nport" ] && log "  Port:    $nport (aus laufendem Dienst bzw. Konfiguration)"
    for sv in $svcs; do log "  Dienst:  $(basename "$sv") (bleibt aktiv, wird von der Kachel mitgesteuert)"; done
    log "  Hinweis: Die Kachel zeigt 'Update verfuegbar', bis einmal aktualisiert wurde (vorher Sicherung)."
    return 0
}

# Erste Aktualisierung einer uebernommenen Installation: Sicherung des Ordners anlegen
adopted_backup() {   # id
    id="$1"; appdir="$BASE/apps/$id"
    [ "$(cat "$appdir/.nc_sha" 2>/dev/null)" = adopted ] || return 0
    [ -L "$appdir" ] || return 0
    real=$(readlink -f "$appdir")
    kb=$(du -sk "$real" 2>/dev/null | cut -f1); [ -n "$kb" ] || kb=0
    if [ "$kb" -gt 153600 ]; then
        log "Sicherung uebersprungen (Ordner $((kb/1024)) MB gross): $real"
        return 0
    fi
    mkdir -p "$BASE/backup-adopted"
    bf="$BASE/backup-adopted/$id-$(date +%Y%m%d-%H%M).tar.gz"
    if tar czf "$bf" -C "$(dirname "$real")" "$(basename "$real")" 2>/dev/null; then
        log "Sicherung der bisherigen Installation: $bf"
    else
        rm -f "$bf"; log "WARNUNG: Sicherung der bisherigen Installation fehlgeschlagen"
    fi
}

# Bisherige Autostart-Dienste einer uebernommenen Installation ablegen, damit nc-<id> den Port bekommt
adopted_retire() {   # id
    id="$1"
    [ -s "$BASE/adopted/$id.svc" ] || return 0
    while IFS= read -r sv; do
        [ -x "$sv" ] || continue
        "$sv" stop >/dev/null 2>&1; "$sv" disable >/dev/null 2>&1
        log "Bisheriger Autostart-Dienst deaktiviert: $(basename "$sv") (Datei bleibt erhalten)"
    done < "$BASE/adopted/$id.svc"
    : > "$BASE/adopted/$id.svc"
}

# Anwendung installieren bzw. aktualisieren
deploy_app() {   # id
    id="$1"
    name=$(app_field "$id" 2); repo=$(app_field "$id" 3); port=$(app_field "$id" 4)
    entry=$(app_field "$id" 5); subdir=$(app_field "$id" 6); envs=$(app_field "$id" 7)
    args=$(app_field "$id" 9)
    [ -n "$repo" ] || { log "Unbekannte Anwendung: $id"; return 1; }
    appdir="$BASE/apps/$id"
    if [ ! -f "$appdir/.nc_ok" ] && adopt_app "$id"; then return 0; fi
    log "=== $name ($repo) ==="
    # eine Weiterleitung, die nach einem Verschieben auf diesen Port zeigt, wird bei der Installation entfernt
    [ -e "$INITD/nc-fwd-$id" ] && sh "$BASE/bin/nc-forward.sh" del "$id"

    tmp=$(mktemp -d /tmp/nc.XXXXXX)
    sha=$(remote_sha "$repo")
    if ! fetch_repo "$repo" "$tmp"; then
        log "FEHLER: Repo $(repo_path "$repo") nicht ladbar (privat oder Name falsch?). Bei privaten Repos Token in $BASE/github_token ablegen."
        rm -rf "$tmp"; return 1
    fi
    src=$(ls -d "$tmp"/x/*/ 2>/dev/null | head -n1); src=${src%/}
    [ -d "$src" ] || { log "FEHLER: Archiv leer"; rm -rf "$tmp"; return 1; }

    mkdir -p "$appdir"
    adopted_backup "$id"

    # Repo gewechselt (z. B. MQTT-Dashboard-MK3 -> MK4): alte Dateien entfernen,
    # Einstellungen (*.json) vorher sichern und fuer die neue Version bereitstellen
    oldrepo=$(cat "$appdir/.nc_repo" 2>/dev/null)
    [ -z "$oldrepo" ] && [ "$id" = "dashboard" ] && [ -f "$appdir/.nc_ok" ] && oldrepo="MQTT-Dashboard-MK3"
    if [ -n "$oldrepo" ] && [ "$oldrepo" != "$repo" ]; then
        log "Repo-Wechsel $oldrepo -> $repo: Einstellungen werden uebernommen"
        mkdir -p "$tmp/keep"
        oldwd=$(cat "$appdir/.nc_workdir" 2>/dev/null); [ -d "$oldwd" ] || oldwd="$appdir"
        for f in "$oldwd"/*.json "$appdir"/*.json; do [ -f "$f" ] && cp_n "$f" "$tmp/keep"; done
        "$INITD/nc-$id" stop 2>/dev/null
        find "$appdir" -mindepth 1 -maxdepth 1 ! -name daten -exec rm -rf {} +    # Datenordner bleibt
    fi
    echo "$repo" > "$appdir/.nc_repo"

    # Linux: der Installer des Klingelbildschirms ist fuer OpenWrt - hier laeuft klingel_server.py direkt (ffmpeg per apt)
    if [ "$NC_OS" = linux ]; then
        case "$entry" in
            @*) entry=klingel_server.py
                command -v ffmpeg >/dev/null 2>&1 || { log "Installiere ffmpeg (apt) ..."; apt-get install -y ffmpeg >/dev/null 2>&1 || log "WARNUNG: ffmpeg nicht installierbar - RTSP-Kameras gehen erst nach: apt-get install ffmpeg"; } ;;
        esac
    fi

    # Repos mit eigenem Installer (z. B. Klingelbildschirm: ffmpeg, Autostart, Konfig)
    case "$entry" in
        @*)
            inst="${entry#@}"
            [ -f "$src/$inst" ] || { log "FEHLER: $inst fehlt im Repo"; rm -rf "$tmp"; return 1; }
            log "Starte Installer des Repos ($inst) ..."
            (cd "$src" && sh "./$inst" </dev/null); rc=$?
            [ $rc -ne 0 ] && log "HINWEIS: $inst endete mit Code $rc - pruefe, ob der Dienst trotzdem laeuft"
            # Vom Repo-Installer angelegte Dienste sauber neu starten: erst alle stoppen, uebrig gebliebene
            # (verwaiste) Prozesse der alten Version beenden, dann starten - sonst laeuft die alte Version weiter
            svs=""
            for sv in $(grep -il -e "$id" -e doorbell /etc/init.d/* 2>/dev/null); do
                case "$sv" in /etc/init.d/nc-core|/etc/init.d/nc-firstrun) continue ;; esac
                [ -x "$sv" ] && svs="$svs $sv"
            done
            for sv in $svs; do "$sv" stop >/dev/null 2>&1; done
            sleep 2
            for sig in TERM KILL; do
                for pid in $(nc_ps | grep -i -e "$id" -e doorbell | grep -v -e grep -e Netzwerk-Core | awk '{print $1}'); do
                    [ "$pid" = "$$" ] && continue
                    [ "$sig" = TERM ] && log "Beende alten Prozess $pid"
                    kill -$sig "$pid" 2>/dev/null
                done
                sleep 2
            done
            for sv in $svs; do
                log "Starte Dienst: $(basename "$sv")"
                "$sv" start >/dev/null 2>&1
            done
            sleep 6
            if nc_listen | grep -q ":$port "; then
                log "OK: $name laeuft auf Port $port"
            elif [ $rc -ne 0 ]; then
                log "FEHLER: $inst fehlgeschlagen und $name lauscht nicht auf Port $port"; rm -rf "$tmp"; return 1
            else
                log "WARNUNG: $name lauscht nicht auf Port $port - Log siehe Repo-Anleitung"
            fi
            [ -f "$src/VERSION" ] && cp -f "$src/VERSION" "$appdir/VERSION"
            echo "$sha" > "$appdir/.nc_sha"; touch "$appdir/.nc_ok"
            rm -rf "$tmp"
            return 0 ;;
    esac

    (cd "$src" && find . -type f) | while read -r f; do
        f=${f#./}
        is_skipped "$f" && continue
        dest="$appdir/$f"
        if [ -e "$dest" ] && is_preserved "$f"; then continue; fi
        mkdir -p "$(dirname "$dest")"
        cp -f "$src/$f" "$dest"
    done
    # Dateiliste des Repos merken: alles andere im Ordner sind Einstellungen/Daten (Sicherung per ZIP)
    (cd "$src" && find . -type f) | sed 's#^\./##' | while read -r f; do is_skipped "$f" || echo "$f"; done > "$appdir/.nc_files"

    workdir="$appdir"; [ -n "$subdir" ] && workdir="$appdir/$subdir"
    workdir=$(pick_workdir "$workdir")
    if [ -d "$tmp/keep" ]; then
        for f in "$tmp"/keep/*.json; do [ -f "$f" ] && cp_n "$f" "$workdir"; done
    fi
    old=$(cat "$appdir/.nc_workdir" 2>/dev/null)
    # Alter Programmordner nur loeschen, wenn er wirklich ein anderer ist (nie bei uebernommenen Installationen:
    # dort zeigt apps/<id> per Verknuepfung auf den Originalordner)
    oldr=$(readlink -f "$old" 2>/dev/null); newr=$(readlink -f "$workdir" 2>/dev/null)
    if [ -n "$old" ] && [ -d "$old" ] && [ "$oldr" != "$newr" ]; then
        log "Neuer Versionsordner - uebernehme Einstellungen aus $old"
        for f in "$old"/*.json; do [ -f "$f" ] && cp_n "$f" "$workdir"; done
        if [ ! -L "$appdir" ] && [ ! -e "$BASE/adopted/$id.dir" ]; then rm -rf "$old"; fi
    fi
    echo "$workdir" > "$appdir/.nc_workdir"
    entry=$(resolve_entry "$workdir" "$entry")
    if [ -z "$entry" ]; then
        log "FEHLER: keine Startdatei gefunden in $workdir"; rm -rf "$tmp"; return 1
    fi
    log "Startdatei: $entry"

    # Abhaengigkeiten (Python oder Node.js, je nach Startdatei)
    sys_pkgs "$id"
    # Bluetooth-Dienst auf dem Router einschalten (Ubuntu macht das selbst)
    if [ "$id" = anwesenheit ] && [ "$NC_OS" = openwrt ] && [ -x /etc/init.d/bluetoothd ]; then
        /etc/init.d/bluetoothd enable 2>/dev/null; /etc/init.d/bluetoothd start 2>/dev/null
    fi
    case "$entry" in
        *.js) node_deps ;;
        *)    python_deps ;;
    esac || { rm -rf "$tmp"; return 1; }
    [ "$id" = "homekit" ] && init_homekit
    # Anwendungen mit Port in der Konfigurationsdatei (8080 kollidiert mit der Router-Oberflaeche)
    case "$(set_app_port "$id" "$workdir" "$port")" in
        changed) log "Port in der Konfigurationsdatei auf $port gesetzt" ;;
        error)   log "WARNUNG: Port in $workdir nicht aenderbar - bitte server.port = $port selbst eintragen" ;;
    esac

    [ "$id" = nas ] && entry="$BASE/bin/nc-nas.py"    # Linux-Schicht startet die App
    ensure_pyshims
    adopted_retire "$id"
    # Startskript + Autostart (procd)
    cat > "$BASE/run/$id.sh" <<RUN_EOF
#!/bin/sh
cd "$workdir" || exit 1
[ -r /etc/TZ ] && export TZ="\$(cat /etc/TZ)"
export PYTHONPATH="$appdir/.pylibs:$BASE/pyshims" PYTHONUNBUFFERED=1
exec env $envs $interp "$entry" $args
RUN_EOF
    chmod +x "$BASE/run/$id.sh"

    if [ "$NC_OS" = linux ]; then
        nc_unit_write "nc-$id" "Netzwerk-Core: $name" "/bin/sh $BASE/run/$id.sh" "TimeoutStopSec=15"
    else
    cat > "/etc/init.d/nc-$id" <<INIT_EOF
#!/bin/sh /etc/rc.common
START=95
STOP=10
USE_PROCD=1
start_service() {
    procd_open_instance
    procd_set_param command /bin/sh "$BASE/run/$id.sh"
    procd_set_param respawn 3600 5 0
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}
INIT_EOF
    chmod +x "/etc/init.d/nc-$id"
    fi
    if is_stopped "$id"; then
        "$INITD/nc-$id" stop >/dev/null 2>&1; "$INITD/nc-$id" disable >/dev/null 2>&1
    else
        "$INITD/nc-$id" enable
        "$INITD/nc-$id" restart
        nc_fw_open "$port"
    fi

    echo "$sha" > "$appdir/.nc_sha"
    touch "$appdir/.nc_ok"
    rm -rf "$tmp"

    if is_stopped "$id"; then
        log "$name ist gestoppt und bleibt gestoppt (Starten ueber die Statusseite)"
        return 0
    fi
    sleep 5
    if nc_listen | grep -q ":$port "; then
        log "OK: $name laeuft auf Port $port"
    else
        log "WARNUNG: $name lauscht nicht auf Port $port - Log: $([ "$NC_OS" = openwrt ] && echo "logread | grep nc-$id" || echo "journalctl -u nc-$id")"
        nc_logs "$id" | while IFS= read -r l; do log "  | $l"; done
    fi
    return 0
}
NC_LIB_EOF

# ---------------------------------------------------------------------------
# Update-Script (wird von der Statusseite aufgerufen)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-update.sh" <<'NC_UPDATE_EOF'
#!/bin/sh
. /root/Netzwerk-Core/bin/nc-lib.sh
target="$1"
log "Update gestartet: ${target:-all}"
if [ -z "$target" ] || [ "$target" = "all" ]; then
    # nur bereits installierte Dienste aktualisieren (neue Dienste werden nur auf Wunsch installiert)
    for id in $(installed_ids); do deploy_app "$id"; done
else
    unmark_removed "$target"
    [ -f "$BASE/apps/$target/.nc_ok" ] || rm -f "$BASE/stopped/$target"    # Neuinstallation startet immer
    deploy_app "$target"
fi
sync
log "Update beendet."
NC_UPDATE_EOF

# ---------------------------------------------------------------------------
# TCP-Weiterleitung: nach dem Verschieben eines Dienstes auf ein anderes System bleibt die
# bisherige Adresse (IP + Port) nutzbar - dieses System reicht die Verbindungen weiter
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-fwd.py" <<'NC_FWD_EOF'
#!/usr/bin/env python3
# TCP-Weiterleitung: nc-fwd.py LAUSCHPORT:ZIELHOST:ZIELPORT [...]
import socket, sys, threading


def pump(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except OSError:
        pass
    finally:
        for s in (a, b):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass


def handle(c, host, port):
    try:
        u = socket.create_connection((host, port), 8)
        u.settimeout(None)
        c.settimeout(None)
    except OSError:
        c.close()
        return
    t = threading.Thread(target=pump, args=(u, c), daemon=True)
    t.start()
    pump(c, u)
    t.join(5)
    c.close()
    u.close()


def listen(lp, host, port):
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", lp))
    srv.listen(64)
    while True:
        c, _ = srv.accept()
        threading.Thread(target=handle, args=(c, host, port), daemon=True).start()


if __name__ == "__main__":
    for spec in sys.argv[1:]:
        lp, host, port = spec.split(":")
        threading.Thread(target=listen, args=(int(lp), host, int(port)), daemon=True).start()
    threading.Event().wait()
NC_FWD_EOF

cat > "$BASE/bin/nc-forward.sh" <<'NC_FORWARD_EOF'
#!/bin/sh
# nc-forward.sh add <id> <zielhost> <lauschport:zielport> [...]   |   nc-forward.sh del <id>
. /root/Netzwerk-Core/bin/nc-lib.sh
act="$1"; id="$2"; svc="nc-fwd-$id"
case "$act" in
    add)
        host="$3"; shift 3
        args=""
        for p in "$@"; do args="$args ${p%%:*}:$host:${p#*:}"; done
        cat > "$BASE/run/fwd-$id.sh" <<FWD_EOF
#!/bin/sh
exec /usr/bin/python3 -u $BASE/bin/nc-fwd.py$args
FWD_EOF
        chmod +x "$BASE/run/fwd-$id.sh"
        if [ "$NC_OS" = linux ]; then
            nc_unit_write "$svc" "Netzwerk-Core: Weiterleitung $id" "/bin/sh $BASE/run/fwd-$id.sh" "TimeoutStopSec=10"
        else
            cat > "/etc/init.d/$svc" <<INIT_EOF
#!/bin/sh /etc/rc.common
START=96
STOP=10
USE_PROCD=1
start_service() {
    procd_open_instance
    procd_set_param command /bin/sh "$BASE/run/fwd-$id.sh"
    procd_set_param respawn 3600 5 0
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}
INIT_EOF
            chmod +x "/etc/init.d/$svc"
        fi
        "$INITD/$svc" enable
        "$INITD/$svc" restart
        for p in "$@"; do nc_fw_open "${p%%:*}"; done
        log "Weiterleitung fuer $id eingerichtet ($args )"
        ;;
    del)
        if [ -e "$INITD/$svc" ]; then
            "$INITD/$svc" stop >/dev/null 2>&1; "$INITD/$svc" disable >/dev/null 2>&1
            if [ "$NC_OS" = linux ]; then nc_unit_rm "$svc"; else rm -f "/etc/init.d/$svc"; fi
            log "Weiterleitung fuer $id entfernt"
        fi
        rm -f "$BASE/run/fwd-$id.sh"
        ;;
esac
NC_FORWARD_EOF

cat > "$BASE/bin/nc-fixport.sh" <<'NC_FIXPORT_EOF'
#!/bin/sh
# nc-fixport.sh <id>: Port in der Konfigurationsdatei auf den hier eingestellten Wert setzen (gibt "changed" aus)
. /root/Netzwerk-Core/bin/nc-lib.sh
id="$1"
wd=$(cat "$BASE/apps/$id/.nc_workdir" 2>/dev/null); [ -n "$wd" ] || wd="$BASE/apps/$id"
set_app_port "$id" "$wd" "$(app_field "$id" 4)"
NC_FIXPORT_EOF

# ---------------------------------------------------------------------------
# Dienst deinstallieren (wird von der Statusseite aufgerufen)
#   nc-uninstall.sh <id> keep     Dienst entfernen, Einstellungen/Daten behalten
#   nc-uninstall.sh <id> delete   Dienst samt Daten entfernen
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-uninstall.sh" <<'NC_UNINSTALL_EOF'
#!/bin/sh
. /root/Netzwerk-Core/bin/nc-lib.sh
id="$1"; mode="${2:-keep}"
name=$(app_field "$id" 2)
[ -n "$name" ] || { log "Unbekannte Anwendung: $id"; exit 1; }
appdir="$BASE/apps/$id"
log "Deinstalliere $name (Daten: $([ "$mode" = delete ] && echo loeschen || echo behalten)) ..."

# Autostart-Dienste stoppen und entfernen (eigener Dienst + ggf. vom Repo-Installer angelegte)
for s in "$INITD/nc-$id" $(grep -l -e "$appdir/" "$INITD"/* 2>/dev/null); do
    [ -f "$s" ] || continue
    case "$s" in "$INITD/nc-core"|"$INITD/nc-firstrun") continue ;; esac
    "$s" stop >/dev/null 2>&1; "$s" disable >/dev/null 2>&1
    if [ "$NC_OS" = linux ]; then nc_unit_rm "$(basename "$s")"; else rm -f "$s"; fi; log "Dienst entfernt: $(basename "$s")"
done
# uebrig gebliebene Prozesse der Anwendung beenden
for pid in $(nc_ps | grep -F "$appdir/" | grep -v grep | awk '{print $1}'); do
    [ "$pid" = "$$" ] || kill "$pid" 2>/dev/null
done

rm -f "$BASE/run/$id.sh" "$appdir/.nc_ok" "$appdir/.nc_sha" "$appdir/.nc_workdir" "$BASE/stopped/$id"
if [ -L "$appdir" ] || [ -e "$BASE/adopted/$id.dir" ]; then
    # uebernommene Installation: bisherige Dienste stoppen, Verknuepfung loesen, Original-Ordner bleibt
    if [ -s "$BASE/adopted/$id.svc" ]; then
        while IFS= read -r sv; do
            [ -x "$sv" ] && { "$sv" stop >/dev/null 2>&1; "$sv" disable >/dev/null 2>&1; log "Dienst gestoppt und deaktiviert: $(basename "$sv")"; }
        done < "$BASE/adopted/$id.svc"
    fi
    real=$(readlink -f "$appdir" 2>/dev/null)
    [ -n "$real" ] && rm -f "$real"/.nc_repo "$real"/.nc_files "$real"/.nc_req 2>/dev/null
    rm -f "$appdir"; rmdir "$appdir" 2>/dev/null
    rm -f "$BASE/adopted/$id.dir" "$BASE/adopted/$id.svc" "$BASE/adopted/$id.port"
    log "Der urspruengliche Ordner ${real:-} bleibt unveraendert erhalten."
elif [ "$mode" = "delete" ]; then
    rm -rf "$appdir" "$BASE/data/$id"
    log "Programmdateien und Daten geloescht."
else
    log "Einstellungen/Daten bleiben erhalten (bei erneuter Installation wieder da)."
fi
mark_removed "$id"
sync
log "$name wurde deinstalliert. Mit \"Installieren\" auf der Kachel jederzeit wieder einrichten."
NC_UNINSTALL_EOF

# ---------------------------------------------------------------------------
# Hilfsprogramm fuer Python-Pakete, die sich auf dem Router nicht bauen lassen
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-aesshim.py" <<'NC_AESSHIM_EOF'
#!/usr/bin/python3
# Netzwerk-Core: reine Python-Ersatzvariante fuer das Paket "pycryptodome" (nur AES-CBC/ECB und get_random_bytes).
# Wird nur verwendet, wenn pycryptodome auf dem System nicht installierbar/lauffaehig ist (z. B. Router ohne
# passendes Wheel und ohne Compiler). Aufruf: nc-aesshim.py <Zielordner>   (legt <Zielordner>/Crypto/... an)
import os, shutil, sys

AES_SRC = r'''
# Reine Python-Variante (Netzwerk-Core): AES-CBC/ECB, kompatibel zu Crypto.Cipher.AES (Teilmenge)
import os as _os

MODE_ECB = 1
MODE_CBC = 2
block_size = 16
key_size = (16, 24, 32)


def _build():
    sbox = [0] * 256
    p = q = 1
    while True:
        p = (p ^ ((p << 1) & 0xFF) ^ (0x1B if p & 0x80 else 0)) & 0xFF
        q = (q ^ (q << 1)) & 0xFF
        q = (q ^ (q << 2)) & 0xFF
        q = (q ^ (q << 4)) & 0xFF
        if q & 0x80:
            q ^= 0x09
        x = q
        for n in (1, 2, 3, 4):
            x ^= ((q << n) | (q >> (8 - n))) & 0xFF
        sbox[p] = (x ^ 0x63) & 0xFF
        if p == 1:
            break
    sbox[0] = 0x63
    inv = [0] * 256
    for i, v in enumerate(sbox):
        inv[v] = i

    def mul(a, b):
        r = 0
        while b:
            if b & 1:
                r ^= a
            a = ((a << 1) ^ (0x11B if a & 0x80 else 0)) & 0xFF
            b >>= 1
        return r

    m = {k: [mul(i, k) for i in range(256)] for k in (2, 3, 9, 11, 13, 14)}
    return sbox, inv, m


_SBOX, _INV, _M = _build()
_M2, _M3, _M9, _M11, _M13, _M14 = (_M[k] for k in (2, 3, 9, 11, 13, 14))


def _expand(key):
    nk = len(key) // 4
    nr = nk + 6
    w = [list(key[4 * i:4 * i + 4]) for i in range(nk)]
    rcon = 1
    for i in range(nk, 4 * (nr + 1)):
        t = list(w[i - 1])
        if i % nk == 0:
            t = t[1:] + t[:1]
            t = [_SBOX[b] for b in t]
            t[0] ^= rcon
            rcon = ((rcon << 1) ^ (0x11B if rcon & 0x80 else 0)) & 0xFF
        elif nk > 6 and i % nk == 4:
            t = [_SBOX[b] for b in t]
        w.append([a ^ b for a, b in zip(w[i - nk], t)])
    return [sum((w[4 * r + c] for c in range(4)), []) for r in range(nr + 1)], nr


def _enc_block(rk, nr, blk):
    s = [b ^ k for b, k in zip(blk, rk[0])]
    for r in range(1, nr + 1):
        s = [_SBOX[b] for b in s]
        s = [s[0], s[5], s[10], s[15], s[4], s[9], s[14], s[3], s[8], s[13], s[2], s[7], s[12], s[1], s[6], s[11]]
        if r != nr:
            o = []
            for c in range(0, 16, 4):
                a0, a1, a2, a3 = s[c:c + 4]
                o += [_M2[a0] ^ _M3[a1] ^ a2 ^ a3, a0 ^ _M2[a1] ^ _M3[a2] ^ a3,
                      a0 ^ a1 ^ _M2[a2] ^ _M3[a3], _M3[a0] ^ a1 ^ a2 ^ _M2[a3]]
            s = o
        s = [b ^ k for b, k in zip(s, rk[r])]
    return bytes(s)


def _dec_block(rk, nr, blk):
    s = [b ^ k for b, k in zip(blk, rk[nr])]
    for r in range(nr - 1, -1, -1):
        s = [s[0], s[13], s[10], s[7], s[4], s[1], s[14], s[11], s[8], s[5], s[2], s[15], s[12], s[9], s[6], s[3]]
        s = [_INV[b] for b in s]
        s = [b ^ k for b, k in zip(s, rk[r])]
        if r != 0:
            o = []
            for c in range(0, 16, 4):
                a0, a1, a2, a3 = s[c:c + 4]
                o += [_M14[a0] ^ _M11[a1] ^ _M13[a2] ^ _M9[a3], _M9[a0] ^ _M14[a1] ^ _M11[a2] ^ _M13[a3],
                      _M13[a0] ^ _M9[a1] ^ _M14[a2] ^ _M11[a3], _M11[a0] ^ _M13[a1] ^ _M9[a2] ^ _M14[a3]]
            s = o
    return bytes(s)


class _Cipher:
    def __init__(self, key, mode, iv):
        if len(key) not in key_size:
            raise ValueError("Incorrect AES key length (%d bytes)" % len(key))
        if mode not in (MODE_ECB, MODE_CBC):
            raise ValueError("Modus nicht unterstuetzt")
        self._rk, self._nr = _expand(bytes(key))
        self._mode = mode
        self._enc_iv = self._dec_iv = bytes(iv) if iv is not None else b"\0" * 16
        if mode == MODE_CBC and len(self._enc_iv) != 16:
            raise ValueError("Incorrect IV length (it must be 16 bytes long)")
        self.block_size = 16

    def encrypt(self, data):
        data = bytes(data)
        if len(data) % 16:
            raise ValueError("Data must be aligned to block boundary in CBC mode")
        out = []
        prev = self._enc_iv
        for i in range(0, len(data), 16):
            blk = data[i:i + 16]
            if self._mode == MODE_CBC:
                blk = bytes(a ^ b for a, b in zip(blk, prev))
            prev = _enc_block(self._rk, self._nr, blk)
            out.append(prev)
        self._enc_iv = prev
        return b"".join(out)

    def decrypt(self, data):
        data = bytes(data)
        if len(data) % 16:
            raise ValueError("Data must be aligned to block boundary in CBC mode")
        out = []
        prev = self._dec_iv
        for i in range(0, len(data), 16):
            blk = data[i:i + 16]
            plain = _dec_block(self._rk, self._nr, blk)
            if self._mode == MODE_CBC:
                plain = bytes(a ^ b for a, b in zip(plain, prev))
            prev = blk
            out.append(plain)
        self._dec_iv = prev
        return b"".join(out)


def new(key, mode=MODE_ECB, *args, **kw):
    iv = kw.get("iv") or kw.get("IV")
    if iv is None and args:
        iv = args[0]
    return _Cipher(key, mode, iv)
'''

PADDING_SRC = '''# PKCS#7 wie Crypto.Util.Padding (nur dieses Verfahren)
def pad(data, block_size, style="pkcs7"):
    if style != "pkcs7":
        raise ValueError("Nur PKCS#7")
    n = block_size - len(data) % block_size
    return bytes(data) + bytes([n]) * n


def unpad(data, block_size, style="pkcs7"):
    if style != "pkcs7":
        raise ValueError("Nur PKCS#7")
    if not data or len(data) % block_size:
        raise ValueError("Padding is incorrect.")
    n = data[-1]
    if not 1 <= n <= block_size or bytes(data[-n:]) != bytes([n]) * n:
        raise ValueError("PKCS#7 padding is incorrect.")
    return bytes(data[:-n])
'''

FILES = {
    "Crypto/__init__.py": "# Netzwerk-Core: reine Python-Ersatzvariante (nur AES und Random)\n",
    "Crypto/Cipher/__init__.py": "",
    "Crypto/Cipher/AES.py": AES_SRC,
    "Crypto/Random/__init__.py": "import os as _os\n\n\ndef get_random_bytes(n):\n    return _os.urandom(n)\n",
    "Crypto/Util/__init__.py": "",
    "Crypto/Util/Padding.py": PADDING_SRC,
}

target = sys.argv[1]
shutil.rmtree(os.path.join(target, "Crypto"), ignore_errors=True)
for rel, txt in FILES.items():
    p = os.path.join(target, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(txt)
print("ok")
NC_AESSHIM_EOF
chmod +x "$BASE/bin/nc-aesshim.py"
cat > "$BASE/bin/nc-pipdeps.py" <<'NC_PIPDEPS_EOF'
#!/usr/bin/python3
# Netzwerk-Core: Python-Pakete installieren, wenn die Gesamtinstallation scheitert
# (z. B. weil Pillow auf dem Router nicht gebaut werden kann: kein C-Compiler, kein Wheel).
# 1) die gelisteten Pakete ohne Abhaengigkeiten, 2) Abhaengigkeiten einzeln: erst als fertiges
# Wheel, bei reinem Python notfalls aus dem Quelltext, schwere Native-Pakete werden uebersprungen.
import glob, os, re, subprocess, sys

target, req = sys.argv[1], sys.argv[2]
HEAVY = {"pillow", "numpy", "scipy", "pandas", "lxml", "cryptography", "pydantic-core", "grpcio",
         "opencv-python", "matplotlib", "scikit-learn", "cffi", "pyzmq", "psycopg2", "pycryptodome"}
FORCE_FAIL = set(os.environ.get("NC_PIP_SKIP", "").split())   # Testhilfe
PIP = [sys.executable, "-m", "pip", "install", "--no-cache-dir", "--disable-pip-version-check",
       "--upgrade", "--target", target]


def norm(n):
    return re.sub(r"[-_.]+", "-", n).lower()


def run(args):
    return subprocess.run(PIP + args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0


def pkg_ok(spec, binary_only=False):
    name = norm(re.split(r"[=<>~!;\[ ]", spec, 1)[0])
    if name in FORCE_FAIL:
        return False
    return run((["--only-binary=:all:"] if binary_only else []) + ["--no-deps", spec])


try:
    from pip._vendor.packaging.requirements import Requirement
except Exception:
    Requirement = None

fatal = 0
for line in open(req, encoding="utf-8", errors="replace").read().splitlines():
    line = line.split("#", 1)[0].strip()
    if not line or line.startswith("-"):
        continue
    name = norm(re.split(r"[=<>~!;\[ ]", line, 1)[0])
    if pkg_ok(line) or pkg_ok(name):
        print("OK " + name)
    elif name in HEAVY:
        print("SKIPPED " + name)
    else:
        print("FEHLT " + line)
        fatal += 1

skip = set()
for _ in range(6):
    have = {norm(os.path.basename(d)[:-10].rsplit("-", 1)[0]) for d in glob.glob(os.path.join(target, "*.dist-info"))}
    todo = {}
    for meta in glob.glob(os.path.join(target, "*.dist-info", "METADATA")):
        for l in open(meta, encoding="utf-8", errors="replace"):
            if not l.startswith("Requires-Dist:"):
                continue
            txt = l.split(":", 1)[1].strip()
            if Requirement is not None:
                try:
                    r = Requirement(txt)
                    if r.marker is not None and not r.marker.evaluate({"extra": ""}):
                        continue
                    nm, spec = norm(r.name), r.name + str(r.specifier)
                except Exception:
                    continue
            else:
                if "extra" in txt:
                    continue
                spec = re.split(r"[;(]", txt, 1)[0].strip()
                nm = norm(re.split(r"[=<>~!\[ ]", spec, 1)[0])
            if nm not in have and nm not in skip:
                todo[nm] = spec
    if not todo:
        break
    for nm, spec in todo.items():
        if pkg_ok(spec, True) or (nm not in HEAVY and pkg_ok(spec)) or pkg_ok(nm, True):
            print("OK " + nm)
        else:
            skip.add(nm)
            print("SKIPPED " + nm)
sys.exit(1 if fatal else 0)
NC_PIPDEPS_EOF

# ---------------------------------------------------------------------------
# Erkennung bereits vorhandener Installationen (ohne Netzwerk-Core eingerichtet)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-adopt.py" <<'NC_ADOPT_EOF'
#!/usr/bin/python3
# Netzwerk-Core: bereits vorhandene Installation eines Dienstes finden (ohne etwas zu aendern).
# Aufruf: nc-adopt.py <id> <repo> <startdatei> <katalog-port> [unterordner]
# Ausgabe (nur wenn gefunden): DIR=, WORKDIR=, PORT= (nur wenn abweichend), SVC= (je Autostart-Skript)
import glob, json, os, re, sys

BASE = os.environ.get("NC_BASE", "/root/Netzwerk-Core")
ROOTS = os.environ.get("NC_ADOPT_ROOTS", "/root:/opt:/srv:/usr/local:/mnt:/home").split(":")
INITD = os.environ.get("NC_INITD", "/etc/init.d")
PROC = os.environ.get("NC_PROC", "/proc")
SKIPDIRS = {"node_modules", "__pycache__", "site-packages", "dist-packages", ".git", "tmp", "lib", "share",
            "backup", "backup-core", "backup-data", "backup-adopted", "bin", "include", "venv", ".venv"}


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


def main(argv):
    aid, repo, entry, cport = argv[1], argv[2], argv[3], int(argv[4] or 0)
    subdir = argv[5] if len(argv) > 5 else ""
    if aid in ("homekit",):
        return 1
    base = repo.split("/")[-1]
    full = norm(base)
    short = norm(re.sub(r"-?MK\d+$", "", base, flags=re.I))
    claimed = set()
    for f in glob.glob(os.path.join(BASE, "adopted", "*.dir")):
        try:
            claimed.add(os.path.realpath(open(f).read().strip()))
        except OSError:
            pass

    def name_ok(d):
        n = norm(d)
        if not n:
            return False
        if n == full or n == short or (len(aid) >= 5 and n == aid):
            return True
        if short and short in n and len(short) >= 8:        # z. B. "MQTT-Dashboard-MK3-main"
            return True
        return len(n) >= 10 and n in short and len(n) / float(len(short) or 1) >= 0.6   # z. B. "Outfit-Dashboard"

    def vdirs(p):
        try:
            v = sorted((x for x in glob.glob(os.path.join(p, "V[0-9]*")) if os.path.isdir(x)),
                       key=lambda x: [int(t) for t in re.findall(r"\d+", os.path.basename(x))])
        except Exception:
            v = []
        return v[-1:]

    def workdir_of(d):
        cands = [d]
        if subdir:
            cands.append(os.path.join(d, subdir))
        cands += vdirs(d)
        if subdir:
            cands += vdirs(os.path.join(d, subdir))
        for c in cands:
            if entry.startswith("@"):
                if os.path.isfile(os.path.join(c, entry[1:])) or glob.glob(os.path.join(c, "*.py")):
                    return c
            else:
                names = [entry] if entry and entry != "auto" else []
                for n in names + ["app.py", "main.py", "server.py"]:
                    if os.path.isfile(os.path.join(c, n)):
                        return c
        return ""

    found = []
    nb = os.path.realpath(BASE)
    for r in ROOTS:
        if not r or not os.path.isdir(r):
            continue
        r = os.path.realpath(r)
        for dirpath, dirs, _ in os.walk(r):
            depth = dirpath[len(r):].count(os.sep)
            dirs[:] = [x for x in dirs if not x.startswith(".") and x not in SKIPDIRS
                       and os.path.realpath(os.path.join(dirpath, x)) != nb]
            if depth >= 3:
                dirs[:] = []
            for x in dirs:
                p = os.path.join(dirpath, x)
                if os.path.islink(p) or not name_ok(x) or os.path.realpath(p) in claimed:
                    continue
                wd = workdir_of(p)
                if wd:
                    found.append((depth, -os.path.getmtime(p), p, wd))
    services = []
    if not found and not entry.startswith("@"):
        return 1
    found.sort()
    d, wd = ("", "")
    if found:
        d, wd = found[0][2], found[0][3]

    # Autostart-Skripte, die diesen Ordner (oder bei der Klingel: Klingel/Doorbell) verwenden
    try:
        for n in sorted(os.listdir(INITD)):
            fp = os.path.join(INITD, n)
            if n.startswith("nc-") or not os.path.isfile(fp):
                continue
            try:
                txt = open(fp, encoding="utf-8", errors="replace").read(20000)
            except OSError:
                continue
            if (d and d in txt) or (entry.startswith("@") and re.search(r"klingel|doorbell", txt, re.I)):
                services.append(fp)
    except OSError:
        pass
    if not d and not services:
        return 1

    # Port: laufender Prozess (Ordner als Arbeitsverzeichnis) -> config.json -> Katalog
    ports = set()
    try:
        inode_port = {}
        for t in ("tcp", "tcp6"):
            try:
                lines = open(os.path.join(PROC, "net", t)).read().splitlines()[1:]
            except OSError:
                continue
            for l in lines:
                f = l.split()
                if len(f) > 9 and f[3] == "0A":
                    inode_port[f[9]] = int(f[1].rsplit(":", 1)[1], 16)
        if d:
            for pid in os.listdir(PROC):
                if not pid.isdigit():
                    continue
                pp = os.path.join(PROC, pid)
                try:
                    cwd = os.path.realpath(os.path.join(pp, "cwd"))
                    cmd = open(os.path.join(pp, "cmdline"), "rb").read().replace(b"\0", b" ").decode("utf-8", "replace")
                except OSError:
                    continue
                if not (cwd == os.path.realpath(d) or cwd.startswith(os.path.realpath(d) + os.sep) or d in cmd):
                    continue
                for fd in glob.glob(os.path.join(pp, "fd", "*")):
                    try:
                        m = re.match(r"socket:\[(\d+)\]", os.readlink(fd))
                    except OSError:
                        continue
                    if m and m.group(1) in inode_port:
                        ports.add(inode_port[m.group(1)])
    except Exception:
        pass
    port = 0
    if ports:
        port = cport if cport in ports else min(ports)
    elif wd:
        for cf in (os.path.join(wd, "config.json"), os.path.join(d, "config.json"),
                   os.path.join(wd, base + ".json"), os.path.join(d, base + ".json")):
            try:
                j = json.load(open(cf, encoding="utf-8-sig"))
            except Exception:
                continue
            v = (j.get("server") or {}).get("port") if isinstance(j.get("server"), dict) else None
            v = v or (j.get("web") or {}).get("port") if isinstance(j.get("web"), dict) else v
            v = v or j.get("port")
            try:
                v = int(v)
            except (TypeError, ValueError):
                continue
            if 0 < v < 65536:
                port = v
                break

    print("DIR=" + d)
    print("WORKDIR=" + wd)
    if port and port != cport:
        print("PORT=%d" % port)
    for s in services:
        print("SVC=" + s)
    return 0


sys.exit(main(sys.argv))
NC_ADOPT_EOF

# ---------------------------------------------------------------------------
# Selbst-Update: neueste Version dieses Skripts aus GitHub holen und im
# Update-Modus ausfuehren (wird von der Statusseite aufgerufen)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-selfupdate.sh" <<'NC_SELFUPDATE_EOF'
#!/bin/sh
# Auf eine Kopie umschalten: das Update ueberschreibt dieses Skript, waehrend es laeuft.
if [ "$NC_SU_COPY" != "1" ]; then
    cp "$0" /tmp/nc-selfupdate-run.sh && NC_SU_COPY=1 exec /bin/sh /tmp/nc-selfupdate-run.sh "$@"
fi
. /root/Netzwerk-Core/bin/nc-lib.sh
SELF_REPO=Scorch1262/Network-Core-MK1
SELF_FILE=netzwerk-core-install.sh

say() { log "$*"; echo "$*" > "$BASE/selfupdate.last"; }
fail() { say "FEHLER: $* - Selbst-Update abgebrochen."; rm -rf "$tmp"; exit 1; }

log "Selbst-Update gestartet"
tmp=$(mktemp -d /tmp/nc-self.XXXXXX) || fail "kein temporaerer Ordner"
f="$tmp/$SELF_FILE"

# Download ohne CDN-Cache: erst GitHub-API (immer aktuell), dann raw mit Cache-Umgehung
got=0
for br in main master; do
    for m in api raw; do
        rm -f "$f"
        if [ $m = api ]; then
            gh_curl -H "Accept: application/vnd.github.raw" -o "$f" \
                "https://api.github.com/repos/$SELF_REPO/contents/$SELF_FILE?ref=$br" 2>/dev/null
        else
            gh_curl -o "$f" "https://raw.githubusercontent.com/$SELF_REPO/$br/$SELF_FILE?nc=$(date +%s)" 2>/dev/null
        fi
        if [ -s "$f" ] && head -n1 "$f" | grep -q '^#!/bin/sh'; then got=1; log "Skript geladen ($m, Branch $br, $(wc -c < "$f") Bytes)"; break 2; fi
    done
done
[ $got = 1 ] || fail "Skript konnte nicht von GitHub geladen werden ($SELF_REPO, Datei $SELF_FILE im Hauptverzeichnis)"

head -n1 "$f" | grep -q '^#!/bin/sh' || fail "heruntergeladene Datei ist kein Shell-Skript"
sh -n "$f" 2>/dev/null || fail "heruntergeladenes Skript hat Syntaxfehler"
grep -q 'NC_SELF_UPDATE' "$f" || fail "die Version auf GitHub kennt den Update-Modus nicht - bitte manuell ausfuehren"

oldv=$(sed -n 's/^NC_VERSION = "\(.*\)"/\1/p' "$BASE/bin/nc-core.py" | head -n1)
newv=$(sed -n 's/^NC_VERSION = "\(.*\)"/\1/p' "$f" | head -n1)
log "Version: ${oldv:-?} -> ${newv:-?}"
[ "$oldv" = "$newv" ] && log "HINWEIS: GitHub liefert dieselbe Version (${newv:-?}). Wurde die neue Datei im Hauptverzeichnis hochgeladen und NC_VERSION erhoeht?"

cp "$f" "$BASE/netzwerk-core-install.sh"
if NC_SELF_UPDATE=1 NC_SKIP_NETWORK=1 /bin/sh "$f"; then
    rm -rf "$tmp"
    sync
    say "Selbst-Update $(date '+%H:%M'): Version ${oldv:-?} -> ${newv:-?} abgeschlossen."
    # Statusseite erst ganz zum Schluss neu starten (dieses Skript wird von ihr gestartet)
    ( sleep 3; "$INITD/nc-core" restart ) >/dev/null 2>&1 &
    exit 0
fi

say "FEHLER: das neue Skript (Version ${newv:-?}) ist fehlgeschlagen - vorherige Version ${oldv:-?} wiederhergestellt. Details: Protokoll."
if [ -d "$BASE/backup-core/bin" ]; then
    cp -f "$BASE"/backup-core/bin/* "$BASE/bin/" 2>/dev/null
    [ -f "$BASE/backup-core/apps.conf" ] && cp -f "$BASE/backup-core/apps.conf" "$BASE/apps.conf"
    log "Rollback abgeschlossen."
fi
rm -rf "$tmp"
( sleep 3; "$INITD/nc-core" restart ) >/dev/null 2>&1 &
exit 1
NC_SELFUPDATE_EOF

# ---------------------------------------------------------------------------
# Statusseite "Netzwerk-Core" (nur Python-Standardbibliothek)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-core.py" <<'NC_CORE_EOF'
#!/usr/bin/env python3
"""Netzwerk-Core - Statusseite mit Kacheln und Update-Button."""
import base64, hashlib, hmac, json, os, platform, re, shutil, socket, subprocess, threading, time, urllib.error, urllib.parse, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

NC_VERSION = "2.2.7"
BASE = os.environ.get("NC_BASE", "/root/Netzwerk-Core")
PORT = int(os.environ.get("NC_PORT", "8090"))
OWNER = "Scorch1262"
CONF = os.path.join(BASE, "apps.conf")
APPS_DIR = os.path.join(BASE, "apps")
LOG = os.path.join(BASE, "update.log")
UPDATE = os.path.join(BASE, "bin", "nc-update.sh")
SELFUPDATE = os.path.join(BASE, "bin", "nc-selfupdate.sh")
SELF_REPO = "Scorch1262/Network-Core-MK1"
SELF_FILE = "netzwerk-core-install.sh"
REMOTE_CORE = {"version": ""}

REMOTE = {}
_lock = threading.Lock()
_proc = None
_moving = False          # ein Dienst wird gerade auf ein anderes System verschoben
STOP_DIR = os.path.join(BASE, "stopped")
MOVED_DIR = os.path.join(BASE, "moved")
RECV_DIR = os.path.join(BASE, "received")


def read(path, limit=400000):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit).strip()
    except OSError:
        return ""


def load_apps():
    apps = []
    for line in read(CONF).splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        p = (line.split("|") + [""] * 8)[:8]
        try:
            port = int(p[3])
        except ValueError:
            port = 0
        ov = read(os.path.join(BASE, "adopted", p[0] + ".port"), 10)
        if ov.isdigit():
            port = int(ov)
        apps.append(dict(id=p[0], name=p[1], repo=p[2], port=port,
                         subdir=p[5], desc=p[7]))
    return apps


def port_up(port):
    try:
        with socket.create_connection(("127.0.0.1", port), 0.6):
            return True
    except OSError:
        return False


VER_RE = re.compile(r"""^[ \t]*(?:APP_|__)?VERSION(?:__)?[ \t]*(?::[ \t]*str[ \t]*)?=[ \t]*['"]v?([0-9][^'"]*)['"]""", re.I | re.M)
CHL_RE = re.compile(r"^#+[ \t]*\[?v?([0-9]+\.[0-9]+(?:\.[0-9]+)?)", re.M)


def app_version(wd, appdir=""):
    for d in (wd, appdir):
        if not d:
            continue
        m = re.search(r'"version"\s*:\s*"([^"]+)"', read(os.path.join(d, "package.json"), 20000))
        if m:
            return m.group(1)
        for n in ("VERSION", "version.txt"):
            v = read(os.path.join(d, n), 50)
            if v and len(v) < 30:
                return v.lstrip("vV")
    try:
        files = sorted(f for f in os.listdir(wd) if f.endswith(".py"))
    except OSError:
        files = []
    for f in files:
        m = VER_RE.search(read(os.path.join(wd, f)))
        if m:
            return m.group(1)
    # Version in einem Unterordner, z. B. app/version.py (System-Monitor MQTT)
    try:
        subs = sorted(x for x in os.listdir(wd) if os.path.isdir(os.path.join(wd, x)) and not x.startswith("."))
    except OSError:
        subs = []
    for x in subs:
        for n in ("version.py", "_version.py", "__init__.py"):
            m = VER_RE.search(read(os.path.join(wd, x, n), 20000))
            if m:
                return m.group(1)
    for d in (wd, appdir):
        if d:
            m = CHL_RE.search(read(os.path.join(d, "CHANGELOG.md"), 20000))
            if m:
                return m.group(1)
    return ""


# Anwendungen, deren "Oeffnen"-Link auf eine andere Seite/Port zeigt (Klingel: Einrichtungsseite)
OPEN_PORT = {"klingel": 8083}


# Eigenes Logo eines Dienstes (nur feste Dateinamen im Programmordner), sonst zeigt die Seite ein erzeugtes Symbol
ICON_NAMES = ("icon.svg", "logo.svg", "favicon.svg", "icon.png", "logo.png", "favicon.png", "apple-touch-icon.png",
              "icon.ico", "logo.ico", "favicon.ico")
ICON_DIRS = ("", "static", "assets", "web", "public", "img", "images", "static/img", "static/images",
             "static/icons", "icons", "resources", "app/static")
ICON_TYPES = {".svg": "image/svg+xml", ".png": "image/png", ".ico": "image/x-icon"}
_icon_cache = {}
ICON_HTML = ("index.html", "static/index.html", "templates/index.html", "templates/base.html", "web/index.html",
             "public/index.html", "app/static/index.html")
LINK_RE = re.compile(r"<link\b[^>]*>", re.I)


def html_icon(base):
    """Logo, das die Webseite des Dienstes selbst als Symbol angibt (<link rel="icon" href=...>)."""
    rb = os.path.realpath(base)
    for h in ICON_HTML:
        txt = read(os.path.join(base, h), 200000)
        if not txt:
            continue
        for tag in LINK_RE.findall(txt):
            if not re.search(r"rel=[\"'][^\"']*icon", tag, re.I):
                continue
            m = re.search(r"href=[\"']([^\"'#?]+)", tag, re.I)
            if not m or m.group(1).startswith(("http:", "https:", "data:", "//")):
                continue
            href = m.group(1).lstrip("/")
            for cand in (os.path.join(base, href), os.path.join(base, os.path.dirname(h), href),
                         os.path.join(base, "static", href[7:] if href.startswith("static/") else href)):
                try:
                    rc = os.path.realpath(cand)
                    if (rc.startswith(rb + os.sep) and os.path.splitext(rc)[1].lower() in ICON_TYPES
                            and os.path.isfile(rc) and 0 < os.path.getsize(rc) <= 400 * 1024):
                        return rc
                except OSError:
                    pass
    return ""


def icon_token(path):
    """Aendert sich, sobald ein Dienst ein neues/anderes Logo mitbringt (ersetzt dann das erzeugte Symbol)."""
    try:
        st = os.stat(path)
        return "%d-%d" % (st.st_mtime, st.st_size)
    except OSError:
        return ""


def find_icon(app_id):
    hit = _icon_cache.get(app_id)
    if hit and time.time() - hit[0] < 20:
        return hit[1]
    found = ""
    ad = os.path.join(APPS_DIR, app_id)
    if os.path.exists(os.path.join(ad, ".nc_ok")):
        bases = []
        try:
            bases.append(workdir_of(app_id))
        except Exception:
            pass
        bases.append(ad)
        for b in bases:
            for sub in ICON_DIRS:
                for n in ICON_NAMES:
                    f = os.path.join(b, sub, n) if sub else os.path.join(b, n)
                    try:
                        if os.path.isfile(f) and not os.path.islink(f) and 0 < os.path.getsize(f) <= 400 * 1024:
                            found = f
                            break
                    except OSError:
                        pass
                if found:
                    break
            if found:
                break
        if not found:
            for b in bases:
                found = html_icon(b)
                if found:
                    break
    _icon_cache[app_id] = (time.time(), found)
    return found


def app_status(a):
    d = os.path.join(APPS_DIR, a["id"])
    installed = os.path.exists(os.path.join(d, ".nc_ok"))
    wd = read(os.path.join(d, ".nc_workdir"), 500) or (os.path.join(d, a["subdir"]) if a["subdir"] else d)
    local = read(os.path.join(d, ".nc_sha"), 60)
    remote = REMOTE.get(a["repo"], "")
    moved = None
    mf = os.path.join(MOVED_DIR, a["id"] + ".json")
    if os.path.exists(mf):
        if installed:
            try:
                os.remove(mf)       # wieder hier installiert: alter Verschiebe-Eintrag ist hinfaellig
            except OSError:
                pass
        else:
            try:
                moved = json.load(open(mf, encoding="utf-8"))
            except (OSError, ValueError):
                moved = None
            if moved is not None and not moved.get("forward"):
                moved = None        # ohne Weiterleitung keine Beziehung zum neuen System
                try:
                    os.remove(mf)
                except OSError:
                    pass
    if moved is None and not installed:
        # Weiterleitung laeuft, aber der Merkzettel fehlt (z. B. nach einer Uebernahme): aus dem Weiterleitungsdienst herstellen
        fw = read(os.path.join(BASE, "run", "fwd-" + a["id"] + ".sh"), 2000)
        if fw and os.path.exists(os.path.join(INITD, "nc-fwd-" + a["id"])):
            m = re.search(r"nc-fwd\.py\s+(\d+):([^:\s]+):(\d+)", fw)
            if m:
                moved = dict(name=m.group(2), host=m.group(2), port=int(m.group(3)), forward=True, ts="")
    received = None
    rf = os.path.join(RECV_DIR, a["id"] + ".json")
    if os.path.exists(rf):
        if not installed:
            try:
                os.remove(rf)       # hier nicht mehr installiert: Markierung hinfaellig
            except OSError:
                pass
        else:
            try:
                received = json.load(open(rf, encoding="utf-8"))
            except (OSError, ValueError):
                received = None
            if received is not None and not received.get("forward"):
                received = None     # ohne Weiterleitung keine Beziehung zum frueheren System
                try:
                    os.remove(rf)
                except OSError:
                    pass
    return dict(id=a["id"], name=a["name"], desc=a["desc"], port=a["port"], received=received,
                open_port=OPEN_PORT.get(a["id"], a["port"]), web=True, manage=True, installed=installed,
                up=port_up(a["port"]) if installed else False,
                stopped=installed and os.path.exists(os.path.join(STOP_DIR, a["id"])),
                moved=moved,
                version=app_version(wd, d) if installed else "",
                help=(a["id"] == "homekit"), icon=icon_token(find_icon(a["id"])),
                adopted=(read(os.path.join(BASE, "adopted", a["id"] + ".dir"), 400) or "Dienst") if os.path.exists(os.path.join(BASE, "adopted", a["id"] + ".dir")) else "",
                update=bool(installed and local and remote and local != remote))


def all_status():
    apps = [app_status(a) for a in load_apps()]
    apps.append(dict(id="mosquitto", name="Mosquitto Broker",
                     desc="MQTT-Broker dieses Routers", port=1883, web=False,
                     manage=False, installed=True, up=port_up(1883), icon="",
                     stopped=os.path.exists(os.path.join(STOP_DIR, "mosquitto")), moved=None,
                     version="", update=False))
    return apps


INITD = os.environ.get("NC_INITD", "/etc/init.d")   # Ubuntu: $BASE/initd (Wrapper um systemd)
NET = os.path.join(BASE, "bin", "nc-network.sh")
UNINSTALL = os.path.join(BASE, "bin", "nc-uninstall.sh")


def help_homekit(host):
    d = os.path.join(BASE, "data", "homekit")
    pin = read(os.path.join(d, "pincode"), 40)
    user = read(os.path.join(d, "username"), 40)
    if not pin or not os.path.exists(os.path.join(APPS_DIR, "homekit", ".nc_ok")):
        return dict(title="HomeKit2MQTT - Einrichtung", creds=[], tips=[], steps=[dict(
            t="Noch nicht installiert",
            d="HomeKit2MQTT ist nicht installiert. Auf der Kachel \"Installieren\" klicken; danach steht hier die Anleitung mit den Zugangsdaten.")])
    digits = pin.replace("-", "")
    creds = [["HomeKit-Code (Home-App)", pin + "  (manuell: " + digits + ")"],
             ["Bridge-Name", "Netzwerk-Core"],
             ["Bridge-ID", user],
             ["Web-Oberfl\u00e4che", "http://%s:51888/" % host],
             ["Web-Login Benutzer", "homekit"],
             ["Web-Login Passwort", pin],
             ["MQTT-Broker (dieser Router)", "%s:1883  (intern 127.0.0.1)" % host],
             ["HomeKit-Port (TCP)", "51826"]]
    steps = [
        dict(t="Voraussetzungen", d="iPhone/iPad (Home-App) muss im selben Netzwerk sein wie der Router. Die Kachel HomeKit2MQTT muss mit gr\u00fcnem Punkt \"l\u00e4uft\" anzeigen."),
        dict(t="Bridge in der Home-App hinzuf\u00fcgen", d="Home-App \u00f6ffnen \u2192 \"+\" \u2192 \"Gerät hinzuf\u00fcgen\" \u2192 \"Weitere Optionen\u2026\" \u2192 die Bridge \"Netzwerk-Core\" antippen. Die Meldung \"Nicht zertifiziertes Zubeh\u00f6r\" mit \"Trotzdem hinzuf\u00fcgen\" best\u00e4tigen."),
        dict(t="Code eingeben", d="\"Code manuell eingeben\" w\u00e4hlen und den HomeKit-Code oben eintragen (%s). Danach Raum und Namen w\u00e4hlen und fertig." % digits),
        dict(t="Web-Oberfl\u00e4che \u00f6ffnen", d="Auf der Kachel \"\u00d6ffnen\" klicken (oder %s im Browser aufrufen) und mit Benutzer \"homekit\" und dem Pincode als Passwort anmelden." % ("http://%s:51888/" % host)),
        dict(t="Ger\u00e4te anlegen", d="In der Web-Oberfl\u00e4che ein neues Ger\u00e4t hinzuf\u00fcgen: Name, Typ (z. B. Lightbulb, Switch, TemperatureSensor) und die MQTT-Topics f\u00fcr Status (Werte vom Ger\u00e4t) und Setzen (Befehle an das Ger\u00e4t) eintragen und speichern. Als Broker dient der Mosquitto dieses Routers. Die Feldnamen k\u00f6nnen je nach Programmversion leicht abweichen."),
        dict(t="Testen", d="Einen Wert ver\u00f6ffentlichen, z. B. mosquitto_pub -h %s -t <Status-Topic> -m <Wert>, und in der Home-App pr\u00fcfen, ob sich das Ger\u00e4t \u00e4ndert. Neue Ger\u00e4te erscheinen meist sofort, sonst die Home-App kurz schlie\u00dfen und neu \u00f6ffnen." % host)]
    tips = ["Bridge wird nicht gefunden: gleiches Netzwerk/VLAN pr\u00fcfen, Port 51826 (TCP) und Multicast (Bonjour) m\u00fcssen durchgelassen werden; notfalls Router und iPhone neu starten.",
            "Neu koppeln: Bridge in der Home-App entfernen, hier auf der Kachel \"Deinstallieren\" (Daten l\u00f6schen) und danach \"Installieren\". Es entstehen ein neuer Code und eine neue Bridge-ID, die hier dann automatisch angezeigt werden.",
            "Die Zugangsdaten liegen auf dem Router in /root/Netzwerk-Core/data/homekit/ (pincode, username)."]
    return dict(title="HomeKit2MQTT - Einrichtung", creds=creds, steps=steps, tips=tips)


def sh(cmd):
    try:
        return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                              universal_newlines=True, timeout=5).stdout.strip()
    except Exception:
        return ""


def net_status():
    ip = sh(["sh", "-c", "ubus call network.interface.lan status 2>/dev/null | "
                         "jsonfilter -e '@[\"ipv4-address\"][0].address'"])
    return dict(proto=sh(["uci", "-q", "get", "network.lan.proto"]), ip=ip,
                dhcp_server=sh(["uci", "-q", "get", "dhcp.lan.ignore"]) != "1")


ETAGS = {}


def fetch_sha(repo):
    """Neuester Commit-SHA. Mit ETag: unveraenderte Antworten (304) zaehlen nicht gegen das GitHub-Limit."""
    hdr = {"Accept": "application/vnd.github.sha", "User-Agent": "netzwerk-core"}
    tok = read(os.path.join(BASE, "github_token"), 200)
    if tok:
        hdr["Authorization"] = "token " + tok
    for br in ("main", "master"):
        key = repo + "@" + br
        h = dict(hdr)
        if key in ETAGS:
            h["If-None-Match"] = ETAGS[key][0]
        try:
            req = urllib.request.Request(
                "https://api.github.com/repos/%s/commits/%s" % (repo if "/" in repo else OWNER + "/" + repo, br), headers=h)
            with urllib.request.urlopen(req, timeout=10) as r:
                s = r.read().decode().strip()
                et = r.headers.get("ETag")
            if re.fullmatch(r"[0-9a-f]{40}", s):
                if et:
                    ETAGS[key] = (et, s)
                return s
        except urllib.error.HTTPError as e:
            if e.code == 304 and key in ETAGS:
                return ETAGS[key][1]
        except Exception:
            continue
    return ""


def vtuple(v):
    return tuple(int(x) for x in re.findall(r"\d+", v or "")[:4])


def fetch_core_version():
    hdr = {"User-Agent": "netzwerk-core"}
    tok = read(os.path.join(BASE, "github_token"), 200)
    if tok:
        hdr["Authorization"] = "token " + tok
    for br in ("main", "master"):
        try:
            req = urllib.request.Request(
                "https://raw.githubusercontent.com/%s/%s/%s?nc=%d" % (SELF_REPO, br, SELF_FILE, int(time.time())), headers=hdr)
            with urllib.request.urlopen(req, timeout=15) as r:
                head = r.read(300000).decode("utf-8", "replace")
            m = re.search(r'^NC_VERSION\s*=\s*"([^"]+)"', head, re.M)
            if m:
                return m.group(1)
        except Exception:
            continue
    return ""


def selfupdate_last():
    p = os.path.join(BASE, "selfupdate.last")
    try:
        if time.time() - os.path.getmtime(p) > 3600:
            return ""
    except OSError:
        return ""
    return read(p, 400)


def core_status():
    rv = REMOTE_CORE["version"]
    newer = bool(rv) and vtuple(rv) > vtuple(NC_VERSION)
    return dict(version=NC_VERSION, remote=rv, update=newer, last=selfupdate_last())


_refresh_busy = False
_refresh_last = [0.0, False]   # Zeitpunkt des letzten Laufs, ob alles abgerufen werden konnte


def refresh_once():
    global _refresh_busy
    if _refresh_busy:
        return
    _refresh_busy = True
    ok = True
    try:
        v = fetch_core_version()
        if v:
            REMOTE_CORE["version"] = v
        else:
            ok = False
        for a in load_apps():
            s = fetch_sha(a["repo"])
            if s:
                REMOTE[a["repo"]] = s
            else:
                ok = False
    finally:
        _refresh_last[0] = time.time()
        _refresh_last[1] = ok
        _refresh_busy = False


def refresh_soon():
    """Beim Aufruf der Seite im Hintergrund pruefen, wenn der letzte Abruf aelter als 60 s ist."""
    if not _refresh_busy and time.time() - _refresh_last[0] > 60:
        threading.Thread(target=refresh_once, daemon=True).start()


def refresher():
    while True:
        refresh_once()
        # bei Fehlern (z. B. Netz noch nicht da) bald erneut, sonst alle 5 Minuten
        time.sleep(300 if _refresh_last[1] else 30)


_restoring = False


def running():
    return _restoring or _moving or (_proc is not None and _proc.poll() is None)


def start_uninstall(target, mode):
    global _proc
    with _lock:
        if running():
            return False
        f = open(LOG, "w")
        _proc = subprocess.Popen(["/bin/sh", UNINSTALL, target, mode], stdout=f,
                                 stderr=subprocess.STDOUT)
        f.close()
        return True


def start_selfupdate():
    global _proc
    with _lock:
        if running():
            return False
        f = open(LOG, "w")
        # eigene Sitzung: das Skript startet die Statusseite am Ende selbst neu
        _proc = subprocess.Popen(["/bin/sh", SELFUPDATE], stdout=f,
                                 stderr=subprocess.STDOUT, start_new_session=True)
        f.close()
        return True


def start_update(target):
    global _proc
    with _lock:
        if running():
            return False
        f = open(LOG, "w")
        _proc = subprocess.Popen(["/bin/sh", UPDATE, target], stdout=f,
                                 stderr=subprocess.STDOUT)
        f.close()
        return True


INDEX = r"""<!doctype html>
<html lang="de"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Netzwerk-Core</title>
<style>
:root{--bg:#0f1318;--card:#1a212b;--line:#2a3441;--txt:#e6edf3;--mut:#8b98a8;--acc:#3b82f6;--ok:#22c55e;--bad:#ef4444;--warn:#f59e0b}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--txt);font:15px/1.4 -apple-system,system-ui,Segoe UI,sans-serif}
header{display:flex;flex-wrap:wrap;gap:12px;align-items:center;justify-content:space-between;padding:18px 22px;border-bottom:1px solid var(--line)}
h1{margin:0;font-size:22px}
.sub{color:var(--mut);font-size:13px}
.sub.bad{color:var(--bad)}
.grp{margin:26px 0 10px;font-size:13px;font-weight:600;color:var(--mut);text-transform:uppercase;letter-spacing:.06em;border-bottom:1px solid var(--line);padding-bottom:6px}
.ver{margin-left:auto;font-size:12px;color:var(--mut);white-space:nowrap}
main{padding:22px;max-width:1200px;margin:0 auto}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:14px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;display:flex;flex-direction:column;gap:8px}
.head{display:flex;align-items:center;gap:8px}
.head h3{margin:0;font-size:17px}
.dot{width:10px;height:10px;border-radius:50%;flex:none}
.lw{position:relative;flex:none;width:38px;height:38px}
.lw .dot{position:absolute;right:-3px;bottom:-3px;width:12px;height:12px;border:2px solid var(--card)}
.logo{width:38px;height:38px;border-radius:10px;display:inline-flex;align-items:center;justify-content:center;overflow:hidden}
.logo svg{width:22px;height:22px}
.logo.own{background:#fff;padding:3px;box-sizing:border-box}
.logo img{width:100%;height:100%;object-fit:contain}
#mbox:has(.topo){max-width:1120px}
.topo{width:100%;height:auto;display:block;margin:8px 0}.topo text{font:12px -apple-system,system-ui,sans-serif;fill:var(--txt)}
.topo .mut{fill:var(--mut);font-size:11px}.topo .bx{fill:var(--card);stroke:var(--line);stroke-width:1.5}
.topo .hd{font-weight:600;font-size:13px}.topo .rw{fill:transparent;cursor:default}.topo .rw:hover{fill:rgba(59,130,246,.12)}
.topo path{fill:none;transition:opacity .15s}.topo .dim{opacity:.12}
.tleg{display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--mut);margin:0 0 10px}.tleg i{display:inline-block;width:22px;height:0;border-top:3px solid;vertical-align:middle;margin-right:6px}
#mbox h2{display:flex;align-items:center;gap:12px}
.dot.up{background:var(--ok)}.dot.down{background:var(--bad)}.dot.stop{background:#64748b}.dot.fwd{background:#7c3aed}.bdg{margin:-4px 0 8px}
.badge.gr{background:#475569;color:#fff}.badge.pu{background:#7c3aed;color:#fff}.badge.tl{background:#0e7490;color:#fff}
.tile.fwd{border-style:dashed;border-color:#7c3aed}.tile.rcv{border-color:#0e7490}
details.off{margin-top:28px;border-top:1px solid var(--line)}
details.off>summary{cursor:pointer;padding:12px 0;font-size:13px;font-weight:600;color:var(--mut);text-transform:uppercase;letter-spacing:.06em;list-style:none}
details.off>summary::before{content:'\25B8  '}
details.off[open]>summary::before{content:'\25BE  '}
details.off .grp{margin-top:18px}
.tile.off{opacity:.85}
#mv{margin-bottom:14px;padding:12px 14px;border-radius:10px;background:#1c2a3f;border:1px solid #2b4466;display:flex;gap:12px;align-items:center;justify-content:space-between}
#mv.err{background:#3a2326;border-color:#6b2a30}#mv.ok{background:#16301f;border-color:#245c36}
.sel,.inp{display:block;width:100%;margin:6px 0;padding:10px;border-radius:8px;border:1px solid var(--line);background:transparent;color:inherit;font:inherit}
.sel option{background:var(--card)}
.code{font-family:ui-monospace,Consolas,monospace;word-break:break-all;user-select:all;background:#0a0d11;border:1px solid var(--line);border-radius:8px;padding:10px;font-size:13px}
.chk{display:flex;gap:8px;align-items:flex-start;margin:8px 0;font-size:14px;color:var(--mut)}
.desc{margin:0;color:var(--mut);font-size:13px;flex:1}
.meta{font-size:12px;color:var(--mut)}
.badge{display:inline-block;background:var(--warn);color:#111;border-radius:6px;padding:1px 7px;font-size:11px;font-weight:600}
.row{display:flex;gap:8px;margin-top:4px;flex-wrap:wrap}.row>*{min-width:0}.tile.fwd .row>*{flex:1 1 auto;text-align:center}
a.btn,button{font:inherit;border:0;border-radius:8px;padding:8px 12px;cursor:pointer;text-decoration:none;text-align:center;color:#fff;background:var(--acc)}
a.btn{flex:1}
button.sec{background:#2f3a4a}
button:disabled{opacity:.45;cursor:not-allowed}
a.off{background:#2f3a4a;pointer-events:none;opacity:.5}
pre{background:#0a0d11;border:1px solid var(--line);border-radius:10px;padding:12px;max-height:320px;overflow:auto;font-size:12px;white-space:pre-wrap;margin-top:18px}
#err{color:var(--bad)}
button.del{background:#3a2326;color:#fca5a5}
.gear{position:relative;flex:none;font-size:18px;line-height:1;padding:7px 12px}
.pip{position:absolute;top:4px;right:4px;width:9px;height:9px;border-radius:50%;background:var(--warn)}
a.btn.off{opacity:.45;pointer-events:none}
.row2{display:flex;gap:8px}.row2 button{flex:1;font-size:13px;padding:6px 10px}
#modal{position:fixed;inset:0;background:rgba(0,0,0,.65);display:flex;align-items:flex-start;justify-content:center;padding:24px 12px;overflow:auto;z-index:9}
#modal[hidden],#mv[hidden],#net[hidden]{display:none}
.box{background:var(--card);border:1px solid var(--line);border-radius:14px;max-width:720px;width:100%;padding:20px}
.box h2{margin:0 0 12px;font-size:20px}
.box h4{margin:18px 0 8px;font-size:14px;color:var(--mut);text-transform:uppercase;letter-spacing:.04em}
.cred{display:grid;grid-template-columns:minmax(150px,220px) 1fr;gap:4px 12px;font-size:14px}
.cred span:nth-child(odd){color:var(--mut)}
.cred span:nth-child(even){font-family:ui-monospace,Consolas,monospace;word-break:break-all;user-select:all}
ol.steps{padding-left:22px;margin:0}ol.steps li{margin-bottom:12px}
ol.steps b{display:block}ol.steps span{color:var(--mut);font-size:14px}
ul.tips{margin:0;padding-left:20px;color:var(--mut);font-size:14px}ul.tips li{margin-bottom:8px}
</style></head><body>
<header>
 <div><h1>Netzwerk-Core</h1><div class="sub" id="info"></div></div>
 <div class="row" style="margin:0;flex-wrap:wrap"><button id="lock" class="sec">🔓 Passwort</button><button id="sys" class="sec">🔗 Systeme</button><button id="pwr" class="sec">⏻ Rechner</button><button id="self" class="sec">Skript aktualisieren</button><button id="all" class="sec">Alle aktualisieren</button></div>
</header>
<main>
 <div id="err"></div>
 <div id="mv" hidden></div>
 <div class="tile" id="net" style="margin-bottom:14px" hidden></div>
 <div id="grid"></div>
 <pre id="log" hidden></pre>
</main>
<div id="modal" hidden><div class="box" id="mbox"></div></div>
<script>
const $=s=>document.querySelector(s);
{const _f=window.fetch.bind(window);window.fetch=(u,o)=>{o=Object.assign({},o||{});o.headers=Object.assign({'X-NC-Request':'1'},o.headers||{});return _f(u,o);};}
let busy=false;
function el(t,c,x){const e=document.createElement(t);if(c)e.className=c;if(x!==undefined)e.textContent=x;return e;}
let last=null,openId=null,helpOpen=false,openSig='',offOpen=false;
const GROUPS=[
  ['IoT / SmartHome',['mosquitto','flow','dashboard','makro','diagram','kachel','klingel','sentinel','homekit','solar','matter','hmip','bosch','energie','siemens','wallbox','skoda','cupra','anwesenheit']],
  ['Planungs Tools',['netzwerkplan','rohrleitung','kabelmanager','ablaufplan']],
  ['Werkstatt',['bambu']],
  ['Sonstiges',['overwatch','outfit','chat','sysmon','nas']]];
const GEN={
 mosquitto:['#7c3aed','<circle cx="12" cy="12" r="2.5"/><circle cx="5" cy="6" r="1.8"/><circle cx="19" cy="6" r="1.8"/><circle cx="12" cy="20" r="1.8"/><path d="M6.4 7.2l4 3.4M17.6 7.2l-4 3.4M12 14.5v3.7"/>'],
 flow:['#2563eb','<rect x="3" y="4" width="7" height="5" rx="1.2"/><rect x="14" y="15" width="7" height="5" rx="1.2"/><path d="M6.5 9v4a2 2 0 0 0 2 2H13M11.5 13l2 2-2 2"/>'],
 dashboard:['#0891b2','<rect x="3" y="3" width="8" height="8" rx="1.5"/><rect x="13" y="3" width="8" height="5" rx="1.5"/><rect x="13" y="10" width="8" height="11" rx="1.5"/><rect x="3" y="13" width="8" height="8" rx="1.5"/>'],
 makro:['#d97706','<path d="M13 3L5 13.5h6L10 21l9-11.5h-6z"/>'],
 diagram:['#4f46e5','<circle cx="12" cy="5" r="2"/><circle cx="5" cy="18" r="2"/><circle cx="19" cy="18" r="2"/><path d="M11 6.8L6 16.2M13 6.8l5 9.4M7.2 18h9.6"/>'],
 kachel:['#0d9488','<rect x="3" y="3" width="8" height="8" rx="2"/><rect x="13" y="3" width="8" height="8" rx="2"/><rect x="3" y="13" width="8" height="8" rx="2"/><rect x="13" y="13" width="8" height="8" rx="2"/><circle cx="17" cy="17" r="1.6"/>'],
 klingel:['#e11d48','<path d="M6 17v-6a6 6 0 0 1 12 0v6l1.5 2h-15z"/><path d="M10 21a2 2 0 0 0 4 0"/>'],
 homekit:['#ea580c','<path d="M3 11l9-7 9 7"/><path d="M5.5 9.5V20h13V9.5"/><path d="M10 20v-6h4v6"/>'],
 solar:['#ca8a04','<circle cx="12" cy="12" r="4"/><path d="M12 2.5V5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3l1.8 1.8M16.9 16.9l1.8 1.8M5.3 18.7l1.8-1.8M16.9 7.1l1.8-1.8"/>'],
 matter:['#0284c7','<circle cx="12" cy="12" r="2.5"/><ellipse cx="12" cy="12" rx="9" ry="4" transform="rotate(60 12 12)"/><ellipse cx="12" cy="12" rx="9" ry="4" transform="rotate(-60 12 12)"/>'],
 hmip:['#16a34a','<path d="M5 9a10 10 0 0 1 14 0M8 12.5a6 6 0 0 1 8 0"/><circle cx="12" cy="16" r="1.2"/><path d="M12 17.5V21"/>'],
 bosch:['#dc2626','<path d="M12 3c3 4 5 6.5 5 9.5a5 5 0 0 1-10 0C7 9.5 9 7 12 3z"/><path d="M10 13.5a2 2 0 0 0 4 0"/>'],
 energie:['#f59e0b','<path d="M13 2L5 13.5h6L10 22l9-12h-6z"/>'],
 skoda:['#16a34a','<path d="M4 15v-3l2-4h12l2 4v3"/><path d="M4 15h16v2H4z"/><circle cx="8" cy="17.5" r="1.3"/><circle cx="16" cy="17.5" r="1.3"/>'],
 cupra:['#b45309','<path d="M4 15v-3l2-4h12l2 4v3"/><path d="M4 15h16v2H4z"/><circle cx="8" cy="17.5" r="1.3"/><circle cx="16" cy="17.5" r="1.3"/>'],
 anwesenheit:['#2563eb','<path d="M7 7l10 10-5 4V3l5 4L7 17"/>'],
 wallbox:['#16a34a','<rect x="6" y="3" width="12" height="13" rx="2"/><path d="M13 6l-2 3h3l-2 3"/><path d="M12 16v2.5a2 2 0 0 0 2 2h1.5"/>'],
 siemens:['#0e7490','<rect x="4" y="3" width="16" height="18" rx="2"/><circle cx="12" cy="13" r="4"/><path d="M8 7h8"/>'],
 sentinel:['#0f766e','<path d="M12 3l8 3v6c0 4.5-3.2 8-8 9-4.8-1-8-4.5-8-9V6z"/><circle cx="12" cy="11" r="2.5"/>'],
 nas:['#0369a1','<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><path d="M7 7.5h.01M7 16.5h.01"/>'],
 sysmon:['#475569','<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 3v3M15 3v3M9 18v3M15 18v3M3 9h3M3 15h3M18 9h3M18 15h3"/><path d="M9 13l2-2 2 2 2-3"/>'],
 netzwerkplan:['#059669','<rect x="9" y="3" width="6" height="5" rx="1"/><rect x="3" y="16" width="6" height="5" rx="1"/><rect x="15" y="16" width="6" height="5" rx="1"/><path d="M12 8v4M6 16v-4h12v4"/>'],
 rohrleitung:['#0369a1','<path d="M3 7h10a4 4 0 0 1 4 4v10"/><path d="M3 13h4a4 4 0 0 1 4 4v4"/>'],
 kabelmanager:['#b45309','<path d="M9 3v5M15 3v5"/><path d="M6 8h12v3a6 6 0 0 1-12 0z"/><path d="M12 17v4"/>'],
 ablaufplan:['#9333ea','<rect x="3" y="4" width="9" height="4" rx="1"/><rect x="8" y="10" width="9" height="4" rx="1"/><rect x="13" y="16" width="8" height="4" rx="1"/>'],
 bambu:['#15803d','<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M12 12l8-4.5M12 12L4 7.5M12 12v9"/>'],
 overwatch:['#dc2626','<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="4.5"/><path d="M12 12l6-6"/><circle cx="12" cy="12" r="1"/>'],
 outfit:['#c026d3','<path d="M8 3L3 7l3 3 2-1.5V21h8V8.5L18 10l3-3-5-4a4 4 0 0 1-8 0z"/>'],
 chat:['#0ea5e9','<path d="M4 5h16v11H10l-4 4v-4H4z"/>']};
const ICONS={};let lastTxt='';
function logo(a){
  const w=el('span','lw');let l;
  if(a.icon){
    l=el('span','logo own');const i=document.createElement('img');i.alt='';
    const url='/api/icon?id='+encodeURIComponent(a.id)+'&v='+encodeURIComponent(a.icon);
    i.src=ICONS[url]||url;
    if(!ICONS[url]&&!ICONS['~'+url]){ICONS['~'+url]=1;fetch(url).then(r=>r.blob()).then(b=>{const f=new FileReader();f.onload=()=>{ICONS[url]=f.result;};f.readAsDataURL(b);}).catch(()=>{});}
    i.onerror=()=>{const g=genLogo(a.id);l.replaceWith(g);};
    l.append(i);
  }else l=genLogo(a.id);
  w.append(l,el('span','dot '+(a.moved&&!a.installed?'fwd':(a.stopped?'stop':(a.up?'up':'down')))));
  return w;
}
function genLogo(id){
  const g=GEN[id]||['#64748b','<circle cx="12" cy="12" r="6"/>'];
  const s=el('span','logo');s.style.background=g[0];
  s.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'+g[1]+'</svg>';
  return s;
}
function closeModal(){openId=null;helpOpen=false;openSig='';$('#modal').hidden=true;}
function fmtSize(n){return n>=1048576?(n/1048576).toFixed(1)+' MB':n>=1024?Math.round(n/1024)+' KB':n+' B';}
function render(d){
  last=d;
  const inf=$('#info');inf.textContent='Version '+d.version+' · '+location.hostname;
  $('#lock').textContent=d.secured?'🔒 Geschützt':'🔓 Passwort';
  if(d.core&&d.core.update){inf.append(' ');inf.append(el('span','badge','Skript-Update '+d.core.remote+' verfügbar'));}
  if(d.core&&d.core.last){inf.append(el('div',d.core.last.indexOf('FEHLER')>=0?'sub bad':'sub',d.core.last));}
  busy=d.running;
  renderNet(d.net);
  const root=$('#grid');root.replaceChildren();
  const mk=a=>{
    const t=el('div','tile'),h=el('div','head');
    h.append(logo(a),el('h3',null,a.name));
    if(a.stopped)h.append(el('span','badge gr','gestoppt'));
    if(a.version)h.append(el('span','ver','v'+a.version));
    t.append(h);
    if(a.received){t.classList.add('rcv');const q=el('div','bdg');q.append(el('span','badge tl','↩ übernommen von '+a.received.name));t.append(q);}
    if(a.received)t.append(el('div','meta','Übernommen von '+a.received.name+' ('+a.received.host+') · '+a.received.ts+(a.received.forward?' · Dort läuft eine Weiterleitung auf diesen Dienst':'')));
    const r=el('div','row');
    if(a.web){
      const l=el('a','btn'+(a.up?'':' off'),'Öffnen');
      l.href='http://'+location.hostname+':'+(a.open_port||a.port)+'/';l.target='_blank';r.append(l);
    }
    const s=el('button','sec gear','⚙');s.title='Einstellungen';s.setAttribute('aria-label','Einstellungen '+a.name);
    if(a.update)s.append(el('span','pip'));
    s.onclick=()=>openSettings(a.id);r.append(s);
    t.append(r);
    return t;
  };
  const mkFwd=a=>{
    const t=el('div','tile fwd'),h=el('div','head');
    h.append(logo(a),el('h3',null,a.name));
    t.append(h);
    {const q=el('div','bdg');q.append(el('span','badge pu',(a.moved.forward?'⇄ weitergeleitet an ':'→ läuft auf ')+a.moved.name));t.append(q);}
    t.append(el('div','meta','Läuft auf '+a.moved.name+' ('+a.moved.host+':'+a.moved.port+') · verschoben '+a.moved.ts+(a.moved.forward?' · diese Adresse wird dorthin weitergeleitet':'')));
    const r=el('div','row');
    const l=el('a','btn');l.textContent='Öffnen';
    l.href='http://'+(a.moved.forward?location.hostname+':'+a.port:a.moved.host+':'+a.moved.port)+'/';l.target='_blank';r.append(l);
    const c=el('button','sec','Eintrag entfernen');c.disabled=busy;
    c.title='Markierung'+(a.moved.forward?' und Weiterleitung':'')+' entfernen';
    c.onclick=async()=>{if(!confirm('Eintrag'+(a.moved.forward?' und Weiterleitung':'')+' für '+a.name+' entfernen?'))return;await fetch('/api/moved/clear?id='+encodeURIComponent(a.id),{method:'POST'});load();};
    r.append(c);
    const b=el('button','sec','Hier installieren');b.disabled=busy;
    b.onclick=()=>{if(confirm(a.name+' läuft auf '+a.moved.name+'. Trotzdem hier installieren? Eine Weiterleitung von hier wird dabei entfernt.'))upd(a.id);};
    r.append(b);
    t.append(r);
    return t;
  };
  const mkOff=a=>{
    const t=el('div','tile off'),h=el('div','head');
    h.append(logo(a),el('h3',null,a.name));t.append(h);
    t.append(el('p','desc',a.desc));
    if(a.moved){
      t.append(el('div','meta','Läuft jetzt auf '+a.moved.name+' ('+a.moved.host+') · verschoben '+a.moved.ts+(a.moved.forward?' · Weiterleitung von hier aktiv':'')));
    }
    const r=el('div','row');
    if(a.moved){
      const l=el('a','btn');l.textContent='Öffnen';
      l.href='http://'+(a.moved.forward?location.hostname+':'+a.port:a.moved.host+':'+a.moved.port)+'/';l.target='_blank';r.append(l);
    }
    const b=el('button',a.moved?'sec':'','Installieren');b.disabled=busy;
    b.onclick=()=>{
      if(a.moved&&!confirm(a.name+' läuft auf '+a.moved.name+'. Trotzdem hier installieren? Eine Weiterleitung von hier wird dabei entfernt.'))return;
      upd(a.id);
    };
    r.append(b);
    if(a.moved){
      const c=el('button','sec','Eintrag entfernen');c.disabled=busy;
      c.title='Merkzettel und Weiterleitung entfernen';
      c.onclick=async()=>{if(!confirm('Eintrag'+(a.moved.forward?' und Weiterleitung':'')+' für '+a.name+' entfernen?'))return;await fetch('/api/moved/clear?id='+encodeURIComponent(a.id),{method:'POST'});load();};
      r.append(c);
    }
    t.append(r);
    return t;
  };
  const inst=a=>a.installed||!!a.moved;
  GROUPS.forEach(([title,ids],i)=>{
    const items=ids.map(id=>d.apps.find(x=>x.id===id)).filter(Boolean).filter(inst);
    if(i===GROUPS.length-1)d.apps.forEach(a=>{if(inst(a)&&!GROUPS.some(g=>g[1].includes(a.id)))items.push(a);});
    if(!items.length)return;
    root.append(el('h2','grp',title));
    const g=el('div','grid');items.forEach(a=>g.append(a.installed?mk(a):mkFwd(a)));root.append(g);
  });
  const offs=d.apps.filter(a=>!a.installed&&!a.moved);
  if(offs.length){
    const det=document.createElement('details');det.className='off';det.open=offOpen;
    det.ontoggle=()=>{offOpen=det.open;};
    det.append(el('summary',null,'Nicht installierte Dienste ('+offs.length+')'));
    GROUPS.forEach(([title,ids],i)=>{
      const items=ids.map(id=>offs.find(x=>x.id===id)).filter(Boolean);
      if(i===GROUPS.length-1)offs.forEach(a=>{if(!GROUPS.some(g=>g[1].includes(a.id)))items.push(a);});
      if(!items.length)return;
      det.append(el('h2','grp',title));
      const g=el('div','grid');items.forEach(a=>g.append(mkOff(a)));det.append(g);
    });
    root.append(det);
  }
  renderMove(d.move);
  $('#all').disabled=busy;$('#self').disabled=busy;
  if(openId&&!helpOpen){
    const a=d.apps.find(x=>x.id===openId),sig=JSON.stringify([a,busy]);
    if(sig!==openSig)renderSettings();
  }
}
function openSettings(id){openId=id;helpOpen=false;renderSettings();$('#modal').hidden=false;}
function renderSettings(){
  const a=last.apps.find(x=>x.id===openId);
  if(!a){closeModal();return;}
  openSig=JSON.stringify([a,busy]);
  const b=$('#mbox');b.replaceChildren();
  const h=el('h2');h.append(logo(a),el('span',null,a.name));b.append(h);
  b.append(el('p','desc',a.desc));
  const c=el('div','cred');
  const stat=a.stopped?'gestoppt (Autostart aus)':(a.up?'läuft':(a.installed?'läuft nicht':'nicht installiert'));
  c.append(el('span',null,'Status'),el('span',null,stat));
  c.append(el('span',null,'Port'),el('span',null,String(a.port)+(a.open_port&&a.open_port!==a.port?' (Einrichtung: '+a.open_port+')':'')));
  if(a.version)c.append(el('span',null,'Version'),el('span',null,'v'+a.version));
  if(a.adopted)c.append(el('span',null,'Übernommen'),el('span',null,a.adopted));
  if(a.update){const u=el('span');u.append(el('span','badge','Update verfügbar'));c.append(el('span',null,'Update'),u);}
  b.append(c);
  if(busy)b.append(el('p','desc','Es läuft gerade eine Aktion - Ablauf im Protokoll unten auf der Seite.'));
  if(a.installed){
    b.append(el('h4',null,'Dienst'));
    const rr=el('div','row2');
    const rb=el('button','sec','↻ Neustarten');rb.disabled=busy||a.stopped;
    rb.onclick=async()=>{
      if(!confirm(a.name+' neu starten?'+(a.id==='mosquitto'?' Alle MQTT-Verbindungen werden kurz getrennt.':'')))return;
      rb.disabled=true;
      try{await fetch('/api/restart?id='+encodeURIComponent(a.id),{method:'POST'});}catch(e){}
      closeModal();load();loadLog();
    };
    const sb=el('button','sec',a.stopped?'▶ Starten':'■ Stoppen');sb.disabled=busy;
    sb.onclick=async()=>{
      if(!a.stopped&&!confirm(a.name+' stoppen? Der Dienst bleibt aus - auch nach einem Neustart und nach Updates -, bis er hier wieder gestartet wird.'+(a.id==='mosquitto'?' Alle MQTT-Verbindungen werden getrennt.':'')))return;
      sb.disabled=true;
      try{await fetch('/api/'+(a.stopped?'start':'stop')+'?id='+encodeURIComponent(a.id),{method:'POST'});}catch(e){}
      closeModal();load();loadLog();
    };
    rr.append(rb,sb);b.append(rr);
  }
  if(a.manage){
    if(!a.installed)b.append(el('h4',null,'Dienst'));
    const r=el('div','row2');
    const u=el('button',a.update||!a.installed?'':'sec',a.installed?'Update':'Installieren');
    u.disabled=busy;u.onclick=()=>{upd(a.id);closeModal();};r.append(u);
    if(a.installed&&a.help){const x=el('button','sec','❓ Hilfe');x.onclick=()=>help(a.id);r.append(x);}
    if(a.installed){const x=el('button','del','Deinstallieren');x.disabled=busy;x.onclick=()=>{closeModal();uninst(a);};r.append(x);}
    b.append(r);
  }
  if(a.manage&&a.installed&&last&&!last.secured){
    b.append(el('h4',null,'Einstellungen & Daten'));
    b.append(el('p','desc','🔒 Sichern und Hochladen enthalten Zugangsdaten und sind erst möglich, wenn die Statusseite ein Passwort hat.'));
    const g=el('button','sec','Passwort festlegen');g.onclick=()=>{closeModal();secModal();};b.append(g);
  }else if(a.manage&&a.installed){
    b.append(el('h4',null,'Einstellungen & Daten'));
    const info=el('p','desc','Wird geladen ...');b.append(info);
    const r=el('div','row2');
    const dl=el('a','btn','⬇ Sichern (ZIP)');dl.href='/api/backup?id='+encodeURIComponent(a.id);dl.setAttribute('download','');
    const up=el('button','sec','⬆ Hochladen');up.disabled=busy;
    const inp=el('input');inp.type='file';inp.accept='.zip,.json,.ini';inp.hidden=true;
    up.onclick=()=>inp.click();
    const msg=el('p','desc');
    inp.onchange=()=>{if(inp.files[0])doUpload(a,inp.files[0],msg,up);inp.value='';};
    r.append(dl,up,inp);b.append(r,msg);
    b.append(el('p','desc','Hochladen: ZIP einer Sicherung oder eine einzelne Einstellungsdatei (z. B. config.json). Vorher wird automatisch eine Sicherung unter /root/Netzwerk-Core/backup-data/ angelegt, der Dienst startet danach neu.'));
    fetch('/api/files?id='+encodeURIComponent(a.id)).then(x=>x.json()).then(f=>{
      info.textContent=f.total?(f.total+' Datei(en), '+fmtSize(f.size)):'Keine Einstellungs-/Datendateien vorhanden.';
      if(f.total){
        const ul=el('ul','tips');f.files.slice(0,12).forEach(x=>ul.append(el('li',null,x.path+'  ('+fmtSize(x.size)+')')));
        if(f.total>12)ul.append(el('li',null,'… und '+(f.total-12)+' weitere'));
        info.after(ul);
      }else dl.classList.add('off');
    }).catch(()=>{info.textContent='';});
  }
  if(a.manage&&a.installed)moveSection(a,b);
  const x=el('button','sec','Schließen');x.style.marginTop='18px';x.onclick=closeModal;b.append(x);
}
function moveSection(a,b){
  b.append(el('h4',null,'Auf anderes System verschieben'));
  if(!last.secured){
    b.append(el('p','desc','🔒 Verschieben überträgt Einstellungen und Zugangsdaten an ein anderes System und ist erst möglich, wenn die Statusseite ein Passwort hat.'));
    return;
  }
  const box=el('div');b.append(box);
  fetch('/api/peers').then(x=>x.json()).then(p=>{
    const ps=(p.peers||[]);
    if(!ps.length){
      box.append(el('p','desc','Noch kein anderes System gekoppelt. Oben auf "🔗 Systeme" klicken und das andere System mit seinem Kopplungscode eintragen.'));
      return;
    }
    box.append(el('p','desc','Der Dienst wird hier abgeschaltet und auf dem anderen System mit allen Einstellungen und gespeicherten Daten wieder eingerichtet. Läuft er dort auf einem anderen Prozessortyp (ARM/Intel), wird er dort passend neu installiert.'));
    const sel=el('select','sel');
    ps.forEach(q=>{const o=document.createElement('option');o.value=q.host;o.disabled=!q.online;
      o.textContent=q.name+' ('+q.host+(q.arch?', '+q.arch:'')+')'+(q.online?'':' - nicht erreichbar');sel.append(o);});
    const lab=el('label','chk');const cb=document.createElement('input');cb.type='checkbox';
    lab.append(cb,el('span',null,'Bisherige Adresse weiter nutzen: Dieses System leitet '+a.name+' (Port '+a.port+') an das Zielsystem weiter, die Webseite bleibt unter der bisherigen IP-Adresse erreichbar.'));
    const mb=el('button',null,'Verschieben …');mb.disabled=busy;
    mb.onclick=async()=>{
      const q=ps.find(x=>x.host===sel.value);
      if(!q||!q.online)return;
      if(!confirm(a.name+' jetzt auf '+q.name+' ('+q.host+') verschieben?\n\nDer Dienst wird kurz angehalten und hier abgeschaltet (Einstellungen/Daten bleiben als Sicherung hier liegen). Das Ziel installiert ihn neu und spielt alle Daten ein.'+(cb.checked?'\nDie bisherige Adresse bleibt per Weiterleitung nutzbar.':'')))return;
      mb.disabled=true;
      const r=await fetch('/api/move?id='+encodeURIComponent(a.id)+'&host='+encodeURIComponent(q.host)+'&forward='+(cb.checked?1:0),{method:'POST'});
      const j=await r.json().catch(()=>({}));
      if(!r.ok){alert(j.error||'Fehler');mb.disabled=false;return;}
      closeModal();$('#log').hidden=false;load();loadLog();
    };
    box.append(sel,lab,mb);
  }).catch(()=>{});
}
async function doUpload(a,file,msg,btn){
  const zip=/\.zip$/i.test(file.name);
  if(!confirm((zip?'Sicherung ':'Datei ')+file.name+' für '+a.name+' einspielen? Vorhandene Einstellungen/Daten werden ersetzt (automatische Sicherung vorher), der Dienst startet neu.'))return;
  btn.disabled=true;msg.textContent='Wird hochgeladen und eingespielt ...';
  try{
    const r=await fetch('/api/restore?id='+encodeURIComponent(a.id)+'&name='+encodeURIComponent(file.name),{method:'POST',body:file});
    const j=await r.json().catch(()=>({}));
    msg.textContent=r.ok?('✓ '+(j.msg||'fertig')):('Fehler: '+(j.error||('HTTP '+r.status)));
  }catch(e){msg.textContent='Fehler: Verbindung unterbrochen';}
  btn.disabled=false;
}
function renderMove(m){
  const box=$('#mv');
  if(!m||!m.status){box.hidden=true;return;}
  box.hidden=false;box.replaceChildren();box.className=m.status==='error'?'err':(m.status==='done'?'ok':'');
  const t=el('div');
  if(m.status==='running')t.textContent='⏳ Verschieben läuft: '+(m.step||'');
  else t.textContent=(m.status==='done'?'✓ ':'✗ ')+(m.msg||'');
  box.append(t);
  if(m.status!=='running'){const ok=el('button','sec','OK');ok.onclick=async()=>{await fetch('/api/move/ack',{method:'POST'});load();};box.append(ok);}
}
function drawTopo(host,t){
  const NS='http://www.w3.org/2000/svg',W=250,RH=26,HH=48,GX=110,GY=36,PAD=14;
  const servers=[Object.assign({self:true},t.self)];
  t.peers.forEach(q=>{const x=q.topo?Object.assign({},q.topo,{online:true}):{name:q.name,arch:q.arch,os:q.os,version:q.version,ips:[],apps:[],online:false};
    x.hostaddr=q.host;x.name=x.name||q.name;servers.push(x);});
  servers[0].online=true;servers[0].hostaddr=location.hostname;
  const lc=h=>(h||'').toLowerCase();
  const ownerOf=(si,h)=>{h=lc(h);const S=servers[si];
    if(!h||['localhost','127.0.0.1','::1','0.0.0.0'].includes(h))return si;
    for(let i=0;i<servers.length;i++){const v=servers[i];
      if(lc(v.name)===h||lc(v.hostaddr)===h||(v.ips||[]).map(lc).includes(h)||lc(v.name).split('.')[0]===h.split('.')[0]&&h.indexOf('.')<0)return i;}
    return -1;};
  // externe Broker
  const ext=[];
  servers.forEach((S,si)=>S.apps.forEach(a=>(a.mqtt||[]).forEach(h=>{if(ownerOf(si,h)<0&&!ext.includes(h))ext.push(h);})));
  const boxes=servers.map(S=>({title:S.name,sub:(S.self?'dieses System · ':'')+(S.arch||'')+(S.os?' · '+S.os:'')+(S.online?'':' · nicht erreichbar'),rows:S.apps.map(a=>({a})),online:S.online,self:!!S.self}));
  if(ext.length)boxes.push({title:'Externe Broker',sub:'nicht im Netzwerk-Core',rows:ext.map(h=>({ext:h})),online:true,ext:true});
  const cols=Math.min(boxes.length,3),colx=i=>PAD+(i%cols)*(W+GX);
  const rowsN=Math.ceil(boxes.length/cols),rowH=[];
  boxes.forEach((b,i)=>{b.h=HH+Math.max(1,b.rows.length)*RH+10;const r=Math.floor(i/cols);rowH[r]=Math.max(rowH[r]||0,b.h);});
  const rowY=[];let y=PAD;for(let r=0;r<rowsN;r++){rowY[r]=y;y+=rowH[r]+GY;}
  boxes.forEach((b,i)=>{b.x=colx(i);b.y=rowY[Math.floor(i/cols)];});
  const Wd=PAD*2+cols*W+(cols-1)*GX,Ht=y-GY+PAD;
  const svg=document.createElementNS(NS,'svg');svg.setAttribute('viewBox','0 0 '+Wd+' '+Ht);svg.setAttribute('class','topo');
  const mk=(n,at,txt,par)=>{const e=document.createElementNS(NS,n);for(const k in at)e.setAttribute(k,at[k]);if(txt!=null)e.textContent=txt;(par||svg).append(e);return e;};
  const lines=mk('g',{}),nodes=mk('g',{});
  const anchor={};   // "si:id" -> {b,y}
  boxes.forEach((b,i)=>{
    mk('rect',{x:b.x,y:b.y,width:W,height:b.h,rx:12,class:'bx',style:b.online?'':'opacity:.55'},null,nodes);
    mk('circle',{cx:b.x+16,cy:b.y+20,r:5,fill:b.ext?'#f59e0b':(b.online?'#22c55e':'#ef4444')},null,nodes);
    mk('text',{x:b.x+28,y:b.y+24,class:'hd'},b.title,nodes);
    mk('text',{x:b.x+16,y:b.y+41,class:'mut'},b.sub,nodes);
    b.rows.forEach((r,j)=>{
      const cy=b.y+HH+j*RH+RH/2,a=r.a;
      const g=mk('g',{'data-k':i+':'+(a?a.id:'x:'+r.ext)},null,nodes);
      mk('rect',{x:b.x+4,y:cy-RH/2+1,width:W-8,height:RH-2,rx:6,class:'rw'},null,g);
      const moved=a&&!a.installed&&a.moved;
      const col=r.ext?'#f59e0b':moved?'#7c3aed':a.stopped?'#64748b':a.up?'#22c55e':'#ef4444';
      mk('circle',{cx:b.x+18,cy:cy,r:4.5,fill:col},null,g);
      mk('text',{x:b.x+30,y:cy+4},r.ext?r.ext:a.name,g);
      mk('text',{x:b.x+W-12,y:cy+4,class:'mut','text-anchor':'end'},r.ext?'MQTT':(moved?'→ '+a.moved.name:(a.received?'↩ '+a.received:(a.stopped?'gestoppt':':'+a.port))),g);
      anchor[i+':'+(a?a.id:'x:'+r.ext)]={b:i,cy:cy,moved:moved};
    });
  });
  const link=(ka,kb,col,dash,tag,w)=>{
    const A=anchor[ka],B=anchor[kb];if(!A||!B)return;const ba=boxes[A.b],bb=boxes[B.b];let d;
    if(A.b===B.b){const x=ba.x+W-4,o=22+Math.abs(A.cy-B.cy)/10;d='M'+x+' '+A.cy+' C'+(x+o)+' '+A.cy+' '+(x+o)+' '+B.cy+' '+x+' '+B.cy;}
    else{const right=bb.x>ba.x,left=bb.x<ba.x;
      if(right||left){const xa=right?ba.x+W:ba.x,xb=right?bb.x:bb.x+W,m=(xa+xb)/2;d='M'+xa+' '+A.cy+' C'+m+' '+A.cy+' '+m+' '+B.cy+' '+xb+' '+B.cy;}
      else{const xa=ba.x+W,m=xa+40;d='M'+xa+' '+A.cy+' C'+m+' '+A.cy+' '+m+' '+B.cy+' '+(bb.x+W)+' '+B.cy;}}
    const e=mk('path',{d:d,stroke:col,'stroke-width':w||1.8,'stroke-dasharray':dash||'',opacity:.9,'data-l':ka+' '+kb},null,lines);return e;};
  // Server-Verknüpfungen (gekoppelt)
  boxes.forEach((b,i)=>{if(i>0&&i<servers.length){const a=boxes[0],c=b;let d;
    const right=c.x>a.x,left=c.x<a.x;
    if(right||left){const xa=right?a.x+W:a.x,xb=right?c.x:c.x+W,m=(xa+xb)/2,ya=a.y+20,yb=c.y+20;d='M'+xa+' '+ya+' C'+m+' '+ya+' '+m+' '+yb+' '+xb+' '+yb;}
    else{const xa=a.x+W/2,ya=a.y+(c.y>a.y?a.h:0),yb=c.y+(c.y>a.y?0:c.h);d='M'+xa+' '+ya+' L'+xa+' '+yb;}
    mk('path',{d:d,stroke:'#06b6d4','stroke-width':3,'data-l':'srv'+i},null,lines);}});
  // Dienst-Verknüpfungen
  servers.forEach((S,si)=>S.apps.forEach(a=>{
    (a.mqtt||[]).forEach(h=>{const o=ownerOf(si,h);
      if(o>=0)link(si+':'+a.id,o+':mosquitto','#f59e0b','',a.id);
      else link(si+':'+a.id,(boxes.length-1)+':x:'+h,'#f59e0b','4 3',a.id);});
    if(!a.installed&&a.moved){servers.forEach((T,ti)=>{if(ti!==si&&T.apps.some(x=>x.id===a.id&&x.installed))link(si+':'+a.id,ti+':'+a.id,'#7c3aed','6 4',a.id,2.4);});}
  }));
  // Hover: zugehörige Linien hervorheben
  svg.querySelectorAll('g[data-k]').forEach(g=>{
    g.addEventListener('mouseenter',()=>{const k=g.getAttribute('data-k');lines.querySelectorAll('path').forEach(p=>{const l=(p.getAttribute('data-l')||'').split(' ');p.classList.toggle('dim',!l.includes(k));});});
    g.addEventListener('mouseleave',()=>lines.querySelectorAll('path').forEach(p=>p.classList.remove('dim')));});
  const leg=el('div','tleg');
  leg.innerHTML='<span><i style="border-color:#06b6d4"></i>Systeme gekoppelt</span><span><i style="border-color:#f59e0b"></i>Dienst nutzt MQTT-Broker</span><span><i style="border-color:#7c3aed;border-top-style:dashed"></i>Dienst verschoben / weitergeleitet</span>';
  host.replaceChildren(leg,svg);
  if(!t.peers.length){host.append(el('p','desc','Noch kein weiteres System gekoppelt – es wird nur dieses System gezeigt.'));}
}
async function peersModal(){
  const b=$('#mbox');b.replaceChildren(el('h2',null,'Gekoppelte Systeme'));
  helpOpen=true;$('#modal').hidden=false;
  if(!last.secured){
    b.append(el('p','desc','Zum Koppeln und Verschieben muss die Statusseite ein Passwort haben (Kopplungscode und Daten bleiben so geschützt).'));
    const g=el('button',null,'Passwort festlegen');g.onclick=secModal;b.append(g);
    const x=el('button','sec','Schließen');x.style.marginLeft='8px';x.onclick=closeModal;b.append(x);return;
  }
  b.append(el('p','desc','Mit mehreren Netzwerk-Core-Systemen (ARM und Intel gemischt) lassen sich Dienste von einem auf ein anderes System verschieben. Dazu beide Systeme einmal koppeln: auf dem anderen System den Kopplungscode ablesen und hier mit seiner IP eintragen.'));
  let p;
  try{p=await (await fetch('/api/peers')).json();}catch(e){b.append(el('p','desc','Fehler beim Laden'));return;}
  b.append(el('h4',null,'Verknüpfungen'));
  const tw=el('div');b.append(tw);
  fetch('/api/topology').then(r=>r.json()).then(t=>drawTopo(tw,t)).catch(()=>{tw.append(el('p','desc','Ansicht konnte nicht geladen werden.'));});
  b.append(el('h4',null,'Dieses System'));
  b.append(el('p','desc',p.name+' · '+(p.arch||'')+' · Netzwerk-Core '+p.version));
  b.append(el('div','desc','Kopplungscode dieses Systems (zum Eintragen auf dem anderen System):'));
  b.append(el('div','code',p.code));
  b.append(el('h4',null,'Gekoppelte Systeme'));
  if(!p.peers.length)b.append(el('p','desc','Noch keine.'));
  p.peers.forEach(q=>{
    const row=el('div','head');row.style.margin='6px 0';
    const d=el('span','dot '+(q.online?'up':'down'));row.append(d);
    const tx=el('span',null,q.name+' · '+q.host+':'+q.port+(q.arch?' · '+q.arch:'')+(q.version?' · v'+q.version:'')+(q.online?'':' · nicht erreichbar'));tx.style.flex='1';
    const rm=el('button','del','Entfernen');rm.onclick=async()=>{if(!confirm(q.name+' aus der Liste entfernen?'))return;await fetch('/api/peers/remove?host='+encodeURIComponent(q.host),{method:'POST'});peersModal();};
    row.append(tx,rm);b.append(row);
  });
  b.append(el('h4',null,'System hinzufügen'));
  const h=el('input','inp');h.placeholder='IP-Adresse oder Name des anderen Systems';
  const po=el('input','inp');po.placeholder='Port der Statusseite (Standard 8090)';po.inputMode='numeric';
  const c=el('input','inp');c.placeholder='Kopplungscode des anderen Systems';c.autocomplete='off';
  const msg=el('p','desc');
  const add=el('button',null,'Koppeln');
  add.onclick=async()=>{
    msg.textContent='Verbinde ...';
    const r=await fetch('/api/peers/add',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({host:h.value.trim(),port:po.value.trim()||8090,code:c.value.trim()})});
    const j=await r.json().catch(()=>({}));
    if(r.ok){msg.textContent='✓ '+(j.name||'')+' gekoppelt.'+(j.warn?' '+j.warn:'');setTimeout(peersModal,1200);}else msg.textContent='Fehler: '+(j.error||('HTTP '+r.status));
  };
  const x=el('button','sec','Schließen');x.style.marginLeft='8px';x.onclick=closeModal;
  b.append(h,po,c,msg,add,x);
}
function powerModal(){
  const b=$('#mbox');b.replaceChildren(el('h2',null,'Rechner'));
  helpOpen=true;$('#modal').hidden=false;
  const x=el('button','sec','Schließen');x.style.marginLeft='8px';x.onclick=closeModal;
  if(!last.secured){
    b.append(el('p','desc','Neu starten und Herunterfahren ist erst möglich, wenn die Statusseite ein Passwort hat. Sonst könnte jedes Gerät im Netzwerk den Rechner ausschalten.'));
    const g=el('button',null,'Passwort festlegen');g.onclick=secModal;b.append(g,x);return;
  }
  b.append(el('p','desc','System: '+(last.host||location.hostname)+(last.arch?' ('+last.arch+')':'')+'. Alle Dienste werden dabei beendet. Nach dem Herunterfahren ist das System erst wieder erreichbar, wenn es von Hand eingeschaltet wird.'));
  const msg=el('p','desc');
  const act=async(action,text)=>{
    if(!confirm(text))return;
    const r=await fetch('/api/power?action='+action,{method:'POST'});
    const j=await r.json().catch(()=>({}));
    msg.textContent=r.ok?(action==='reboot'?'Neustart läuft - die Seite ist in etwa ein bis zwei Minuten wieder da.':'Das System fährt herunter.'):('Fehler: '+(j.error||r.status));
  };
  const rb=el('button','sec','↻ Neu starten');rb.onclick=()=>act('reboot','Das System '+(last.host||'')+' jetzt neu starten?');
  const pb=el('button','del','⏻ Herunterfahren');pb.onclick=()=>act('poweroff','Das System '+(last.host||'')+' jetzt herunterfahren?');
  const r=el('div','row2');r.append(rb,pb);b.append(r,msg,x);
}
$('#sys').onclick=peersModal;
$('#pwr').onclick=powerModal;
function renderNet(n){
  const box=$('#net');
  if(!n||!n.proto){box.hidden=true;return;}
  box.hidden=false;box.replaceChildren();
  const h=el('div','head');h.append(el('h3',null,'Netzwerk'));
  const mode=n.proto==='static'?'feste IP':'IP per DHCP';
  box.append(h,el('div','meta','Netzwerkteilnehmer ohne Routing (LAN + WAN Port) \u00b7 '+mode+(n.ip?' \u00b7 '+n.ip:'')+' \u00b7 DHCP-Server: '+(n.dhcp_server?'an':'aus')));
  const r=el('div','row');
  const b=el('button','sec',n.dhcp_server?'DHCP-Server ausschalten':'DHCP-Server einschalten');
  b.onclick=async()=>{
    const msg=n.dhcp_server?'DHCP-Server ausschalten? Der Router holt sich seine IP danach wieder per DHCP.'
      :'DHCP-Server einschalten? Nur sinnvoll, wenn im Netzwerk KEIN anderer DHCP-Server l\u00e4uft. Der Router beh\u00e4lt seine aktuelle IP als feste Adresse. Die Verbindung kann kurz abrei\u00dfen.';
    if(!confirm(msg))return;
    await fetch('/api/dhcp?mode='+(n.dhcp_server?'off':'on'),{method:'POST'});
    $('#err').textContent='Netzwerk wird neu gestartet, Seite l\u00e4dt gleich neu ...';
  };
  r.append(b);box.append(r);
}
async function load(){
  try{
    const txt=await (await fetch('/api/status')).text();
    const d=JSON.parse(txt);
    $('#err').textContent='';
    if(txt!==lastTxt){lastTxt=txt;render(d);}
    if(d.running||!$('#log').hidden)loadLog();
  }catch(e){$('#err').textContent='Keine Verbindung zum Netzwerk-Core';}
}
async function loadLog(){
  const d=await (await fetch('/api/log')).json();
  const p=$('#log');p.hidden=false;p.textContent=d.log||'';p.scrollTop=p.scrollHeight;
}
async function uninst(a){
  if(!confirm(a.name+' deinstallieren? Dienst und Autostart werden entfernt.'))return;
  const del=confirm('Auch alle Einstellungen und Daten von '+a.name+' l\u00f6schen?\n\nOK = alles l\u00f6schen\nAbbrechen = Daten behalten (bei erneuter Installation wieder vorhanden)');
  await fetch('/api/uninstall?id='+encodeURIComponent(a.id)+'&data='+(del?'delete':'keep'),{method:'POST'});
  $('#log').hidden=false;load();
}
function secModal(){
  const b=$('#mbox');b.replaceChildren(el('h2',null,'Passwort für die Statusseite'));
  b.append(el('p','desc','Ohne Passwort kann jedes Gerät im Netzwerk Dienste installieren, aktualisieren oder entfernen. Mit Passwort (Benutzer: admin) werden auch Sichern, Hochladen und die HomeKit-Hilfe freigeschaltet. Die Seiten der einzelnen Dienste sind davon nicht betroffen.'));
  const p1=el('input');p1.type='password';p1.placeholder='Neues Passwort (mind. 8 Zeichen)';p1.autocomplete='new-password';
  const p2=el('input');p2.type='password';p2.placeholder='Passwort wiederholen';p2.autocomplete='new-password';
  [p1,p2].forEach(i=>{i.style.cssText='display:block;width:100%;margin:8px 0;padding:10px;border-radius:8px;border:1px solid var(--bd,#444);background:transparent;color:inherit;box-sizing:border-box';});
  const msg=el('p','desc');const r=el('div','row2');
  const ok=el('button',null,'Speichern');
  ok.onclick=async()=>{
    if(p1.value.length<8){msg.textContent='Mindestens 8 Zeichen.';return;}
    if(p1.value!==p2.value){msg.textContent='Die Passwörter stimmen nicht überein.';return;}
    const x=await fetch('/api/auth',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({password:p1.value})});
    if(x.ok){msg.textContent='Gespeichert. Seite wird neu geladen - bitte mit Benutzer admin anmelden.';setTimeout(()=>location.reload(),1500);}
    else{const j=await x.json().catch(()=>({}));msg.textContent=j.error||'Fehler';}
  };
  r.append(ok);
  if(last&&last.secured){const rm=el('button','del','Passwortschutz entfernen');rm.onclick=async()=>{
    if(!confirm('Passwortschutz wirklich entfernen?'))return;
    await fetch('/api/auth',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({remove:true})});location.reload();};r.append(rm);}
  const c=el('button','sec','Schließen');c.onclick=closeModal;r.append(c);
  b.append(p1,p2,msg,r);helpOpen=true;$('#modal').hidden=false;
}
$('#lock').onclick=secModal;
async function help(id){
  const d=await (await fetch('/api/help?id='+encodeURIComponent(id))).json();
  if(d.error){alert(d.error);return;}
  const b=$('#mbox');b.replaceChildren(el('h2',null,d.title));
  if(d.creds&&d.creds.length){
    b.append(el('h4',null,'Zugangsdaten (aktuell)'));
    const c=el('div','cred');d.creds.forEach(x=>c.append(el('span',null,x[0]),el('span',null,x[1])));b.append(c);
  }
  b.append(el('h4',null,'Schritt f\u00fcr Schritt'));
  const ol=el('ol','steps');
  d.steps.forEach(s=>{const li=el('li');li.append(el('b',null,s.t),el('span',null,s.d));ol.append(li);});
  b.append(ol);
  if(d.tips&&d.tips.length){
    b.append(el('h4',null,'Probleme?'));
    const ul=el('ul','tips');d.tips.forEach(t=>ul.append(el('li',null,t)));b.append(ul);
  }
  const x=el('button','sec',openId?'Zur\u00fcck':'Schlie\u00dfen');x.style.marginTop='16px';
  x.onclick=()=>{if(openId){helpOpen=false;openSig='';renderSettings();}else closeModal();};
  b.append(x);helpOpen=true;$('#modal').hidden=false;
}
$('#modal').onclick=e=>{if(e.target.id==='modal')closeModal();};
async function upd(id){
  await fetch('/api/update?id='+encodeURIComponent(id),{method:'POST'});
  $('#log').hidden=false;load();
}
$('#all').onclick=()=>upd('all');
$('#self').onclick=async()=>{
  if(!confirm('Neue Version des Netzwerk-Core-Skripts von GitHub laden und installieren? Die Statusseite startet dabei kurz neu, Daten und Netzwerkeinstellungen bleiben erhalten.'))return;
  await fetch('/api/selfupdate',{method:'POST'});
  $('#log').hidden=false;load();
};
load();setInterval(load,4000);
</script></body></html>
"""


# ---------------------------------------------------------------------------
# Einstellungen/Daten sichern (ZIP-Download) und wiederherstellen (Upload)
# ---------------------------------------------------------------------------
BACKUP_DIR = os.path.join(BASE, "backup-data")
TMP_DIR = os.path.join(BASE, "tmp")
MAX_UPLOAD = 300 * 1024 * 1024
DATA_DIRS = ("data", "daten", "uploads", "print_history")
DATA_NAMES = ("config.json", "markers.json", "config.yaml", "System-Monitor-MQTT-MK1.json")
SKIP_DIRS = {".pylibs", "node_modules", "__pycache__", ".git", "logs", "log", "cache", ".cache", "tmp"}
SKIP_NAMES = {"package-lock.json"}
# Dateien ausserhalb des Programmordners (eigene Installation der Anwendung)
EXTERN = {"klingel": ("/root/Klingel-Dashboard", ["config.ini"])}
CONF_NAMES = ("config.json", "markers.json", "config.ini")


def preserved(rel):
    parts = rel.split("/")
    if parts[-1] in DATA_NAMES:
        return True
    if rel.endswith((".db", ".sqlite", ".sqlite3", ".mbtiles")):
        return True
    return any(p in DATA_DIRS for p in parts[:-1])


def repo_files(app_id):
    return set(read(os.path.join(APPS_DIR, app_id, ".nc_files"), 10 ** 7).splitlines())


def data_ok(rel, repo):
    """Gehoert diese Datei (relativ zum Programmordner) zu den Einstellungen/Daten?"""
    if rel.startswith(".nc_") or rel.endswith((".pyc", ".log", ".tmp")):
        return False
    if os.path.basename(rel) in SKIP_NAMES or any(p in SKIP_DIRS for p in rel.split("/")[:-1]):
        return False
    return preserved(rel) or (bool(repo) and rel not in repo)


# Beim Einspielen einer Sicherung sind nur Datendateien erlaubt, nie Programmcode (sonst Codeausfuehrung als root)
CODE_EXT = (".py", ".pyc", ".pyo", ".pth", ".js", ".mjs", ".cjs", ".sh", ".so", ".dll", ".exe", ".html", ".htm",
            ".cgi", ".pl", ".lua", ".php", ".ko", ".node", ".bat", ".cmd", ".ash", ".bash", ".ps1")
DATA_EXT = (".json", ".ini", ".db", ".sqlite", ".sqlite3", ".mbtiles", ".yaml", ".yml", ".csv", ".txt", ".cfg",
            ".conf", ".toml", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".gpx", ".geojson", ".xml", ".pem", ".key", ".crt")
MAX_UNPACKED = 600 * 1024 * 1024
# Videos/Tonaufnahmen: nicht in Sicherungen (zu gross), nur beim Verschieben auf ein anderes System
MEDIA_EXT = (".mp4", ".mkv", ".webm", ".avi", ".mov", ".ts", ".m4v", ".wav", ".mp3", ".ogg", ".flac")
MEDIA_DIRS = {"clips", "snaps", "recordings", "videos", "video", "timelapse", "media"}


def restore_ok(rel, kind, media=False):
    low = rel.lower()
    if low.endswith(CODE_EXT) or os.path.basename(low).startswith("."):
        return False
    if media and low.endswith(MEDIA_EXT):
        return True
    if kind == "app":
        return low.endswith(DATA_EXT)
    return True


def collect(app_id):
    """Liste (Archivname, voller Pfad) aller Einstellungs-/Datendateien der Anwendung."""
    res = []
    ad = os.path.join(APPS_DIR, app_id)
    repo = repo_files(app_id)
    for root, dirs, files in os.walk(ad):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for f in sorted(files):
            full = os.path.join(root, f)
            rel = os.path.relpath(full, ad).replace(os.sep, "/")
            if data_ok(rel, repo) and os.path.isfile(full) and not os.path.islink(full):
                res.append(("app/" + rel, full))
    dd = os.path.join(BASE, "data", app_id)
    for root, dirs, files in os.walk(dd):
        for f in sorted(files):
            full = os.path.join(root, f)
            if os.path.isfile(full) and not os.path.islink(full):
                res.append(("data/" + os.path.relpath(full, dd).replace(os.sep, "/"), full))
    ex = EXTERN.get(app_id)
    if ex:
        for n in ex[1]:
            full = os.path.join(ex[0], n)
            if os.path.isfile(full):
                res.append(("extern/" + n, full))
    return res


def svc_for(app_id):
    out = []
    p = os.path.join(INITD, "nc-" + app_id)
    if os.path.exists(p):
        out.append(p)
    elif [x for x in read(os.path.join(BASE, "adopted", app_id + ".svc"), 4000).split() if os.path.exists(x)]:
        out.extend(x for x in read(os.path.join(BASE, "adopted", app_id + ".svc"), 4000).split() if os.path.exists(x))
    elif app_id == "mosquitto" and os.path.exists(os.path.join(INITD, "mosquitto")):
        out.append(os.path.join(INITD, "mosquitto"))
    elif app_id == "klingel":
        try:
            for n in sorted(os.listdir(INITD)):
                fp = os.path.join(INITD, n)
                if n.startswith("nc-") or not os.path.isfile(fp):
                    continue
                if re.search(r"klingel|doorbell", read(fp, 20000), re.I):
                    out.append(fp)
        except OSError:
            pass
    return out


def svc_ctl(app_id, action):
    for s in svc_for(app_id):
        try:
            subprocess.run([s, action], timeout=60, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception:
            pass


def restart_service(app_id):
    """Dienst neu starten (im Hintergrund); Ablauf steht im Protokoll, Port wird abschliessend geprueft."""
    global _restoring
    port = 1883 if app_id == "mosquitto" else next((a["port"] for a in load_apps() if a["id"] == app_id), 0)
    try:
        with open(LOG, "w") as f:
            f.write("Neustart von %s ...\n" % app_id)
        svc_ctl(app_id, "restart")
        ok = False
        for _ in range(40):
            time.sleep(1)
            if port and port_up(port):
                ok = True
                break
        with open(LOG, "a") as f:
            f.write(("%s l\u00e4uft wieder (Port %s).\n" % (app_id, port)) if ok else
                    ("WARNUNG: %s antwortet nach 40 s nicht auf Port %s - Protokoll pr\u00fcfen (OpenWrt: logread, Ubuntu: journalctl -u nc-%s).\n" % (app_id, port, app_id)))
    finally:
        _restoring = False


def build_zip(app_id, media=False, skip_media_dirs=False):
    """ZIP mit allen Einstellungs-/Datendateien in eine Temp-Datei schreiben (geoeffnet, Position 0).
    media=True nimmt auch Videos/Tonaufnahmen mit (Verschieben); skip_media_dirs lässt die Medienordner weg."""
    import tempfile
    import zipfile
    os.makedirs(TMP_DIR, exist_ok=True)
    tf = tempfile.TemporaryFile(dir=TMP_DIR)
    entries = collect(app_id)
    if not media:
        entries = [(a, f) for a, f in entries if not a.lower().endswith(MEDIA_EXT)]
    if skip_media_dirs:
        entries = [(a, f) for a, f in entries
                   if not (a.lower().endswith(MEDIA_EXT) or any(p in MEDIA_DIRS for p in a.split("/")[:-1]))]
    with zipfile.ZipFile(tf, "w", zipfile.ZIP_DEFLATED) as z:
        manifest = dict(app=app_id, core=NC_VERSION, created=time.strftime("%Y-%m-%d %H:%M:%S"),
                        files=[a for a, _ in entries])
        z.writestr("nc-backup.json", json.dumps(manifest, indent=1, ensure_ascii=False))
        for arc, full in entries:
            try:
                z.write(full, arc)
            except OSError:
                pass
    tf.seek(0)
    return tf, len(entries)


def safety_backup(app_id):
    """Sicherung vor dem Ueberschreiben; behaelt die letzten 3 je Anwendung."""
    os.makedirs(BACKUP_DIR, exist_ok=True)
    tf, n = build_zip(app_id)
    if n:
        with open(os.path.join(BACKUP_DIR, "%s-%s.zip" % (app_id, time.strftime("%Y%m%d-%H%M%S"))), "wb") as f:
            while True:
                b = tf.read(1 << 20)
                if not b:
                    break
                f.write(b)
    tf.close()
    old = sorted(x for x in os.listdir(BACKUP_DIR) if x.startswith(app_id + "-") and x.endswith(".zip"))
    for x in old[:-3]:
        try:
            os.remove(os.path.join(BACKUP_DIR, x))
        except OSError:
            pass


def safe_join(root, rel):
    rel = rel.replace("\\", "/").lstrip("/")
    if not rel or any(p in ("..", "") for p in rel.split("/")) or ":" in rel.split("/")[0]:
        return None
    full = os.path.normpath(os.path.join(root, rel))
    return full if full.startswith(os.path.normpath(root) + os.sep) else None


def workdir_of(app_id):
    ad = os.path.join(APPS_DIR, app_id)
    wd = read(os.path.join(ad, ".nc_workdir"), 500)
    return wd if wd and os.path.isdir(wd) else ad


def restore_zip(app_id, tmp_path, media=False):
    import zipfile
    try:
        z = zipfile.ZipFile(tmp_path)
    except Exception:
        return 400, dict(error="Die Datei ist kein gültiges ZIP-Archiv.")
    with z:
        try:
            man = json.loads(z.read("nc-backup.json").decode("utf-8-sig"))
        except Exception:
            man = {}
        if man.get("app") and man["app"] != app_id:
            return 400, dict(error="Das ZIP gehört zu \"%s\", nicht zu \"%s\"." % (man["app"], app_id))
        ad = os.path.join(APPS_DIR, app_id)
        repo = repo_files(app_id)
        targets = []
        if sum(i.file_size for i in z.infolist()) > MAX_UNPACKED:
            return 400, dict(error="Das ZIP ist entpackt zu gro\u00df.")
        for info in z.infolist():
            name = info.filename
            if info.is_dir() or name == "nc-backup.json":
                continue
            if (info.external_attr >> 16) & 0o170000 == 0o120000:
                continue  # keine symbolischen Links
            if name.startswith("app/"):
                rel = name[4:]
                dest = safe_join(ad, rel)
                if dest is None or not data_ok(rel, repo) or not restore_ok(rel, "app", media):
                    continue
            elif name.startswith("data/"):
                dest = safe_join(os.path.join(BASE, "data", app_id), name[5:])
                if dest is None or not restore_ok(name[5:], "data", media):
                    continue
            elif name.startswith("extern/") and app_id in EXTERN:
                n = name[7:]
                if n not in EXTERN[app_id][1]:
                    continue
                dest = safe_join(EXTERN[app_id][0], n)
                if dest is None:
                    continue
            else:
                continue
            targets.append((info, dest))
        if not targets:
            return 400, dict(error="Das ZIP enthält keine passenden Einstellungs-/Datendateien für diese Anwendung.")
        safety_backup(app_id)
        svc_ctl(app_id, "stop")
        try:
            for info, dest in targets:
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with z.open(info) as src, open(dest + ".nc_new", "wb") as out:
                    shutil.copyfileobj(src, out)
                os.replace(dest + ".nc_new", dest)
        except Exception as e:
            svc_ctl(app_id, "start")
            return 500, dict(error="Fehler beim Entpacken: %s" % e)
    os.sync()
    svc_ctl(app_id, "start")
    return 200, dict(msg="%d Datei(en) wiederhergestellt, Dienst neu gestartet." % len(targets))


def restore_file(app_id, tmp_path, name):
    name = os.path.basename(name or "")
    if not name:
        return 400, dict(error="Dateiname fehlt.")
    raw = open(tmp_path, "rb").read()
    if name.lower().endswith(".json"):
        try:
            json.loads(raw.decode("utf-8-sig"))
        except Exception:
            return 400, dict(error="Keine gültige JSON-Datei.")
    cands = [full for arc, full in collect(app_id) if os.path.basename(arc) == name]
    if len(cands) == 1:
        dest = cands[0]
    elif len(cands) > 1:
        return 400, dict(error="Der Dateiname \"%s\" ist mehrdeutig - bitte ein ZIP verwenden." % name)
    elif app_id in EXTERN and name in EXTERN[app_id][1]:
        dest = os.path.join(EXTERN[app_id][0], name)
    elif name in CONF_NAMES and os.path.exists(os.path.join(APPS_DIR, app_id, ".nc_ok")):
        dest = os.path.join(workdir_of(app_id), name)
    else:
        return 400, dict(error="Unbekannte Datei \"%s\". Bitte die Sicherung (ZIP) dieses Dienstes hochladen." % name)
    if not restore_ok(os.path.basename(dest), "app"):
        return 400, dict(error="Dateityp nicht erlaubt: Es k\u00f6nnen nur Einstellungs- und Datendateien eingespielt werden.")
    safety_backup(app_id)
    svc_ctl(app_id, "stop")
    try:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest + ".nc_new", "wb") as f:
            f.write(raw)
        os.replace(dest + ".nc_new", dest)
    except Exception as e:
        svc_ctl(app_id, "start")
        return 500, dict(error="Fehler beim Schreiben: %s" % e)
    os.sync()
    svc_ctl(app_id, "start")
    return 200, dict(msg="%s ersetzt, Dienst neu gestartet." % name)


def files_info(app_id):
    items = []
    for arc, full in collect(app_id):
        try:
            items.append(dict(path=arc.split("/", 1)[1] if arc.startswith(("app/", "data/", "extern/")) else arc,
                              size=os.path.getsize(full)))
        except OSError:
            pass
    backups = []
    if os.path.isdir(BACKUP_DIR):
        backups = sorted(x for x in os.listdir(BACKUP_DIR) if x.startswith(app_id + "-") and x.endswith(".zip"))[-3:]
    return dict(files=items[:60], total=len(items),
                size=sum(i["size"] for i in items), backups=backups)



# ---- Zugriffsschutz der Statusseite (optionales Passwort, Benutzer "admin") ----
AUTH_FILE = os.path.join(BASE, "auth.json")
_auth_cache = [None, None]      # (mtime, inhalt)
_auth_ok = {}                   # sha256(Authorization) -> gueltig bis


def auth_cfg():
    try:
        mt = os.stat(AUTH_FILE).st_mtime
    except OSError:
        return None
    if _auth_cache[0] != mt:
        try:
            c = json.load(open(AUTH_FILE, encoding="utf-8"))
            if not (c.get("salt") and c.get("hash")):
                raise ValueError
        except Exception:
            c = {"broken": True}
        _auth_cache[0], _auth_cache[1] = mt, c
    return _auth_cache[1]


def pw_hash(pw, salt):
    return hashlib.pbkdf2_hmac("sha256", pw.encode("utf-8"), bytes.fromhex(salt), 100000).hex()


def set_password(pw):
    salt = os.urandom(16).hex()
    tmp = AUTH_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(dict(user="admin", salt=salt, hash=pw_hash(pw, salt)), f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, AUTH_FILE)
    os.sync()
    _auth_ok.clear()


def check_auth(header):
    cfg = auth_cfg()
    if cfg is None:
        return True
    if cfg.get("broken"):
        return False
    key = hashlib.sha256((header or "").encode("utf-8", "replace")).hexdigest()
    if _auth_ok.get(key, 0) > time.time():
        return True
    try:
        user, _, pw = base64.b64decode((header or "").split(" ", 1)[1]).decode("utf-8").partition(":")
        ok = hmac.compare_digest(user, cfg.get("user", "admin")) and hmac.compare_digest(pw_hash(pw, cfg["salt"]), cfg["hash"])
    except Exception:
        ok = False
    if ok:
        if len(_auth_ok) > 50:
            _auth_ok.clear()
        _auth_ok[key] = time.time() + 600
    else:
        time.sleep(1.0)     # bremst das Durchprobieren von Passwoertern
    return ok



# ---------------------------------------------------------------------------
# Dienste stoppen/starten, Rechner steuern
# ---------------------------------------------------------------------------
def toggle_service(app_id, action):
    """Dienst anhalten (Autostart aus, bleibt auch nach Neustart/Update aus) oder wieder starten."""
    global _restoring
    port = 1883 if app_id == "mosquitto" else next((a["port"] for a in load_apps() if a["id"] == app_id), 0)
    try:
        os.makedirs(STOP_DIR, exist_ok=True)
        marker = os.path.join(STOP_DIR, app_id)
        with open(LOG, "w") as f:
            f.write(("Stoppe %s ...\n" if action == "stop" else "Starte %s ...\n") % app_id)
        if action == "stop":
            open(marker, "w").close()
            svc_ctl(app_id, "disable")
            svc_ctl(app_id, "stop")
            msg = "%s ist gestoppt (Autostart aus)." % app_id
        else:
            try:
                os.remove(marker)
            except OSError:
                pass
            svc_ctl(app_id, "enable")
            svc_ctl(app_id, "start")
            ok = False
            for _ in range(40):
                time.sleep(1)
                if port and port_up(port):
                    ok = True
                    break
            msg = ("%s laeuft (Port %s)." % (app_id, port)) if ok else \
                  "WARNUNG: %s antwortet nach 40 s nicht auf Port %s." % (app_id, port)
        with open(LOG, "a") as f:
            f.write(msg + "\n")
    finally:
        _restoring = False


def power_action(action):
    """Rechner neu starten oder herunterfahren (leicht verzoegert, damit die Antwort noch rausgeht)."""
    if os.path.exists("/etc/openwrt_release"):
        cmd = "reboot" if action == "reboot" else "poweroff"
    else:
        cmd = "systemctl reboot" if action == "reboot" else "systemctl poweroff"
    subprocess.Popen(["/bin/sh", "-c", "sleep 2; sync; " + cmd], stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


# ---------------------------------------------------------------------------
# Mehrere Systeme: koppeln und Dienste von einem System auf ein anderes verschieben
# ---------------------------------------------------------------------------
PEERS_FILE = os.path.join(BASE, "peers.json")
TOKEN_FILE = os.path.join(BASE, "peer_token")
FWD = os.path.join(BASE, "bin", "nc-forward.sh")
MAX_MOVE = 600 * 1024 * 1024
MIN_PEER_VERSION = (2, 0, 0)
FWD_PORTS = {"klingel": [8081, 8082, 8083]}      # sonst nur der Hauptport der Anwendung
MOVE = {}                                         # Zustand des laufenden/letzten Verschiebens
PEER_JOBS = {}                                    # Zielseite: Installation + Einspielen laufen im Hintergrund
_peers_lock = threading.Lock()
_peer_cache = {"t": 0, "data": []}


def my_token():
    t = read(TOKEN_FILE, 100)
    if len(t) < 32:
        t = os.urandom(16).hex()
        tmp = TOKEN_FILE + ".tmp"
        with open(tmp, "w") as f:
            f.write(t)
        os.chmod(tmp, 0o600)
        os.replace(tmp, TOKEN_FILE)
    return t


def load_peers():
    try:
        d = json.load(open(PEERS_FILE, encoding="utf-8"))
        return [p for p in d if p.get("host") and p.get("token")]
    except (OSError, ValueError):
        return []


def save_peers(lst):
    tmp = PEERS_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(lst, f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, PEERS_FILE)
    _peer_cache["t"] = 0


def sys_name():
    return socket.gethostname() or "System"


def os_kind():
    return "openwrt" if os.path.exists("/etc/openwrt_release") else "linux"


def peer_call(peer, method, path, body=None, headers=None, timeout=20, token=None):
    import http.client
    c = http.client.HTTPConnection(peer["host"], int(peer.get("port") or 8090), timeout=timeout)
    h = {"X-NC-Peer": token or peer["token"]}
    h.update(headers or {})
    try:
        c.request(method, path, body=body, headers=h)
        r = c.getresponse()
        data = r.read()
    finally:
        c.close()
    try:
        j = json.loads(data.decode("utf-8"))
    except ValueError:
        j = {}
    return r.status, j


def local_ips():
    ips = set()
    try:
        so = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        so.connect(("192.0.2.1", 9))
        ips.add(so.getsockname()[0])
        so.close()
    except Exception:
        pass
    try:
        ips.add(socket.gethostbyname(socket.gethostname()))
    except Exception:
        pass
    return sorted(i for i in ips if i and not i.startswith("127."))


_HOSTKEYS = ("host", "broker", "server", "addr", "ip", "url")


def app_mqtt_hosts(aid):
    """MQTT-Broker-Adressen aus den JSON-Konfigdateien eines Dienstes (nur Felder unter mqtt/broker)."""
    base = os.path.join(APPS_DIR, aid)
    dirs = [base, os.path.join(base, "data"), os.path.join(base, "daten")]
    try:    # manche Dienste legen ihre Einstellungen eine Ebene tiefer ab (daten/<Name>/)
        dirs += sorted(e.path for e in os.scandir(dirs[-1]) if e.is_dir())
    except OSError:
        pass
    wd = read(os.path.join(base, ".nc_workdir"), 500)
    if wd:
        dirs += [wd, os.path.join(wd, "data"), os.path.join(wd, "daten")]
    out = set()

    def host_of(v):
        v = v.strip()
        if "://" in v:
            v = v.split("://", 1)[1]
        v = v.split("/", 1)[0].split(":", 1)[0].strip()
        return v if re.match(r"^[A-Za-z0-9._-]{1,80}$", v) else ""

    def walk(o, key, inm, depth):
        if depth > 6:
            return
        if isinstance(o, dict):
            for k, v in o.items():
                kk = str(k).lower()
                walk(v, kk, inm or "mqtt" in kk or "broker" in kk, depth + 1)
        elif isinstance(o, list):
            for v in o[:50]:
                walk(v, key, inm, depth + 1)
        elif isinstance(o, str) and inm and any(h in key for h in _HOSTKEYS):
            h = host_of(o)
            if h:
                out.add(h)

    seen = set()
    for d in dirs:
        try:
            names = sorted(os.listdir(d))
        except OSError:
            continue
        for n in names:
            fp = os.path.join(d, n)
            if not n.endswith(".json") or n in ("package.json", "package-lock.json") or fp in seen:
                continue
            seen.add(fp)
            try:
                if os.path.getsize(fp) > 300000:
                    continue
                walk(json.load(open(fp, encoding="utf-8")), "", "mqtt" in n.lower(), 0)
            except (OSError, ValueError):
                pass
    return sorted(out)[:6]


def topo_local():
    apps = [dict(id="mosquitto", name="Mosquitto Broker", port=1883, up=port_up(1883), stopped=False, installed=True,
                 moved=None, mqtt=[])]
    for a in load_apps():
        try:
            st = app_status(a)
        except Exception:
            continue
        if not (st.get("installed") or st.get("moved")):
            continue
        apps.append(dict(id=a["id"], name=a["name"], port=st.get("open_port") or a["port"], up=bool(st.get("up")),
                         stopped=bool(st.get("stopped")), installed=bool(st.get("installed")), moved=st.get("moved"),
                         received=(st.get("received") or {}).get("name", ""),
                         mqtt=app_mqtt_hosts(a["id"]) if st.get("installed") else []))
    return dict(name=sys_name(), arch=platform.machine(), os=os_kind(), version=NC_VERSION, ips=local_ips(), apps=apps)


def peer_info_local():
    return dict(ok=True, name=sys_name(), version=NC_VERSION, arch=platform.machine(), os=os_kind(), topo=topo_local(),
                apps=[dict(id=a["id"], installed=os.path.exists(os.path.join(APPS_DIR, a["id"], ".nc_ok")),
                           port=a["port"]) for a in load_apps()])


def peers_overview():
    """Gekoppelte Systeme mit Erreichbarkeit (kurz zwischengespeichert, Abfragen parallel)."""
    if time.time() - _peer_cache["t"] < 8:
        return _peer_cache["data"]
    peers = load_peers()
    out = [None] * len(peers)

    def one(i, p):
        d = dict(host=p["host"], port=int(p.get("port") or 8090), name=p.get("name") or p["host"], online=False,
                 version="", arch="", os="")
        try:
            st, j = peer_call(p, "GET", "/api/peer/info", timeout=2.5)
            if st == 200 and j.get("ok"):
                d.update(online=True, name=j.get("name") or d["name"], version=j.get("version", ""),
                         arch=j.get("arch", ""), os=j.get("os", ""), topo=j.get("topo"))
        except Exception:
            pass
        out[i] = d

    ts = [threading.Thread(target=one, args=(i, p), daemon=True) for i, p in enumerate(peers)]
    for t in ts:
        t.start()
    for t in ts:
        t.join(3.5)
    data = [o or dict(host=peers[i]["host"], port=8090, name=peers[i]["host"], online=False, version="", arch="", os="")
            for i, o in enumerate(out)]
    _peer_cache.update(t=time.time(), data=data)
    return data


def mlog(msg, step=True):
    if step:
        MOVE["step"] = msg
    try:
        with open(LOG, "a") as f:
            f.write(msg + "\n")
    except OSError:
        pass


class MoveError(Exception):
    pass


def do_move(aid, host, forward):
    """Dienst auf ein anderes System verschieben: dort installieren, Einstellungen/Daten uebertragen,
    hier abschalten, optional Weiterleitung von der bisherigen Adresse einrichten."""
    global _moving
    app = next((a for a in load_apps() if a["id"] == aid), None)
    peer = next((p for p in load_peers() if p["host"] == host), None)
    tf = None
    handed_over = False          # Ziel hat den Dienst fertig uebernommen
    try:
        if not app or not peer:
            raise MoveError("Dienst oder Zielsystem unbekannt")
        with open(LOG, "w") as f:
            f.write("Verschiebe %s auf %s ...\n" % (app["name"], peer.get("name") or host))
        mlog("Pruefe Zielsystem ...")
        try:
            st, info = peer_call(peer, "GET", "/api/peer/info", timeout=10)
        except Exception as e:
            raise MoveError("Zielsystem nicht erreichbar (%s)" % e)
        if st != 200:
            raise MoveError("Kopplungscode wird vom Zielsystem nicht akzeptiert - bitte System neu koppeln")
        if vtuple(info.get("version", "0")) < MIN_PEER_VERSION:
            raise MoveError("Auf dem Zielsystem muss Netzwerk-Core ab Version 2.0.0 laufen")
        entry = next((x for x in info.get("apps", []) if x["id"] == aid), None)
        if not entry:
            raise MoveError("Das Zielsystem kennt diesen Dienst nicht - dort das Skript aktualisieren")
        if entry.get("installed"):
            raise MoveError("Auf dem Zielsystem ist der Dienst bereits installiert")
        st, j = peer_call(peer, "POST", "/api/peer/prepare?id=" + aid, timeout=15)
        if st != 200:
            raise MoveError(j.get("error") or "Zielsystem lehnt das Verschieben ab")
        tport = int(j.get("port") or app["port"])

        mlog("Halte %s auf diesem System an (Daten werden gesichert) ..." % app["name"])
        svc_ctl(aid, "stop")
        time.sleep(2)
        mlog("Packe Einstellungen und Daten ...")
        tf, n = build_zip(aid, media=True)
        tf.seek(0, 2)
        size = tf.tell()
        note = ""
        if size > MAX_MOVE:
            tf.close()
            tf, n = build_zip(aid, media=True, skip_media_dirs=True)
            tf.seek(0, 2)
            size = tf.tell()
            note = " (Videos/Aufnahmen wurden wegen der Groesse nicht mitgenommen)"
            if size > MAX_MOVE:
                raise MoveError("Die Daten sind auch ohne Aufnahmen zu gross zum Verschieben (%d MB)" % (size >> 20))
        tf.seek(0)
        mlog("Uebertrage %d Datei(en), %.1f MB%s ..." % (n, size / 1048576.0, note))
        try:
            st, j = peer_call(peer, "POST", "/api/peer/receive?id=" + aid + "&from=" + urllib.parse.quote(sys_name())
                              + "&fwd=" + ("1" if forward else "0") + "&ports=" + urllib.parse.quote(",".join(str(x) for x in (FWD_PORTS.get(aid) or [app["port"]]))),
                              body=tf, timeout=1800,
                              headers={"Content-Length": str(size), "Content-Type": "application/zip"})
        except Exception as e:
            raise MoveError("Uebertragung fehlgeschlagen (%s)" % e)
        if st != 200:
            raise MoveError(j.get("error") or "Zielsystem hat die Daten nicht angenommen")
        job = j.get("job")
        t0 = time.time()
        while True:
            time.sleep(2)
            try:
                st, j = peer_call(peer, "GET", "/api/peer/job?job=" + urllib.parse.quote(str(job)), timeout=30)
            except Exception:
                if time.time() - t0 > 1800:
                    raise MoveError("Zielsystem antwortet nicht mehr")
                continue
            if j.get("step") and j["step"] != MOVE.get("step"):
                mlog("Zielsystem: " + j["step"])
            if j.get("status") == "done":
                tport = int(j.get("port") or tport)
                if j.get("warn"):
                    mlog("Hinweis: " + j["warn"], step=False)
                break
            if j.get("status") == "error" or st == 404:
                raise MoveError("Zielsystem: " + (j.get("msg") or "Job unbekannt"))
            if time.time() - t0 > 2400:
                raise MoveError("Zeitueberschreitung auf dem Zielsystem")
        handed_over = True

        mlog("Schalte %s auf diesem System ab ..." % app["name"])
        with open(LOG, "a") as f:
            subprocess.run(["/bin/sh", UNINSTALL, aid, "keep"], stdout=f, stderr=subprocess.STDOUT, timeout=300)
        ports = FWD_PORTS.get(aid)
        spec = ["%d:%d" % (p, p) for p in ports] if ports else ["%d:%d" % (app["port"], tport)]
        # Ohne Weiterleitung bleibt keinerlei Beziehung zum frueheren System (kein Merkzettel, keine Kachel)
        try:
            os.remove(os.path.join(MOVED_DIR, aid + ".json"))
        except OSError:
            pass
        if forward:
            os.makedirs(MOVED_DIR, exist_ok=True)
            with open(os.path.join(MOVED_DIR, aid + ".json"), "w", encoding="utf-8") as f:
                json.dump(dict(name=peer.get("name") or host, host=host, port=tport, forward=True,
                               ts=time.strftime("%Y-%m-%d %H:%M")), f)
            mlog("Richte Weiterleitung ein (bisherige Adresse bleibt nutzbar) ...")
            with open(LOG, "a") as f:
                subprocess.run(["/bin/sh", FWD, "add", aid, host] + spec, stdout=f, stderr=subprocess.STDOUT, timeout=60)
        MOVE.update(status="done", step="fertig",
                    msg="%s laeuft jetzt auf %s%s." % (app["name"], peer.get("name") or host,
                                                       " und ist weiter unter der bisherigen Adresse erreichbar" if forward else ""))
        mlog(MOVE["msg"], step=False)
    except Exception as e:
        MOVE.update(status="error", msg=str(e))
        mlog("FEHLER: %s" % e, step=False)
        if not handed_over and app and not os.path.exists(os.path.join(STOP_DIR, aid)):
            svc_ctl(aid, "start")
            mlog("Der Dienst wurde auf diesem System wieder gestartet.", step=False)
        elif handed_over:
            mlog("Der Dienst laeuft bereits auf dem Zielsystem; hier ist er noch nicht ganz abgeschaltet.", step=False)
    finally:
        _moving = False
        if tf is not None:
            try:
                tf.close()
            except Exception:
                pass


def recv_job(job, aid, tmp, origin=None):
    """Zielsystem: Dienst installieren, empfangene Einstellungen/Daten einspielen, starten."""
    global _restoring
    J = PEER_JOBS[job]
    app = next((a for a in load_apps() if a["id"] == aid), None)
    try:
        J.update(step="Installiere %s ..." % app["name"])
        for _ in range(60):
            if start_update(aid):
                break
            time.sleep(5)
        else:
            raise MoveError("Es laeuft gerade eine andere Aktion")
        while running():
            time.sleep(1)
        if not os.path.exists(os.path.join(APPS_DIR, aid, ".nc_ok")):
            raise MoveError("Installation fehlgeschlagen: " + " | ".join(read(LOG)[-600:].splitlines()[-3:]))
        J.update(step="Spiele Einstellungen und Daten ein ...")
        with _lock:
            _restoring = True
        try:
            code, res = restore_zip(aid, tmp, media=True)
        finally:
            _restoring = False
        if code != 200:
            raise MoveError(res.get("error") or "Einspielen fehlgeschlagen")
        J.update(step="Starte %s ..." % app["name"])
        port = app["port"]
        try:    # Port aus der uebernommenen Konfiguration an dieses System anpassen
            r = subprocess.run(["/bin/sh", os.path.join(BASE, "bin", "nc-fixport.sh"), aid], capture_output=True,
                               text=True, timeout=60)
            if "changed" in r.stdout:
                svc_ctl(aid, "restart")
        except Exception:
            pass
        ok = False
        for _ in range(90):
            time.sleep(1)
            if port_up(port):
                ok = True
                break
        if origin and origin.get("forward"):
            try:
                os.makedirs(RECV_DIR, exist_ok=True)
                with open(os.path.join(RECV_DIR, aid + ".json"), "w", encoding="utf-8") as f:
                    json.dump(origin, f)
            except OSError:
                pass
        J.update(status="done", port=port, step="fertig",
                 warn="" if ok else "Der Dienst antwortet noch nicht auf Port %d - Protokoll pruefen." % port)
    except Exception as e:
        J.update(status="error", msg=str(e))
    finally:
        try:
            os.remove(tmp)
        except OSError:
            pass


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _peer_ok(self):
        """Anfragen anderer Netzwerk-Core-Systeme: Kopplungscode statt Passwort."""
        if hmac.compare_digest(self.headers.get("X-NC-Peer", "").encode(), my_token().encode()):
            return True
        time.sleep(1.0)
        self.close_connection = True
        self._send(403, json.dumps(dict(error="Kopplungscode ungueltig")))
        return False

    def _json_body(self, limit=8192):
        try:
            n = int(self.headers.get("Content-Length") or 0)
            return json.loads(self.rfile.read(min(n, limit)).decode("utf-8")) if n > 0 else {}
        except Exception:
            return None

    def _peer_get(self, path):
        if not self._peer_ok():
            return
        if path == "/api/peer/info":
            return self._send(200, json.dumps(peer_info_local()))
        if path == "/api/peer/job":
            j = PEER_JOBS.get(urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("job", [""])[0])
            if not j:
                return self._send(404, json.dumps(dict(status="error", msg="Job unbekannt")))
            return self._send(200, json.dumps(j))
        return self._send(404, json.dumps(dict(error="nicht gefunden")))

    def _peer_post(self, u):
        if not self._peer_ok():
            return
        q = urllib.parse.parse_qs(u.query)
        aid = q.get("id", [""])[0]
        if u.path == "/api/peer/register":
            b = self._json_body()
            if not b or not isinstance(b.get("token"), str) or len(b["token"]) < 32:
                return self._send(400, json.dumps(dict(error="ungueltige Anfrage")))
            host = self.client_address[0]
            with _peers_lock:
                lst = [p for p in load_peers() if p["host"] != host]
                lst.append(dict(host=host, port=int(b.get("port") or 8090), name=str(b.get("name") or host)[:60],
                                token=b["token"]))
                save_peers(lst)
            return self._send(200, json.dumps(dict(ok=True)))
        app = next((a for a in load_apps() if a["id"] == aid), None)
        if u.path == "/api/peer/prepare":
            if not app:
                return self._send(404, json.dumps(dict(error="Dienst unbekannt")))
            if os.path.exists(os.path.join(APPS_DIR, aid, ".nc_ok")):
                return self._send(409, json.dumps(dict(error="Dienst ist hier bereits installiert")))
            if running():
                return self._send(409, json.dumps(dict(error="Auf dem Zielsystem laeuft gerade eine andere Aktion")))
            if port_up(app["port"]) and not os.path.exists(os.path.join(INITD, "nc-fwd-" + aid)):
                return self._send(409, json.dumps(dict(error="Port %d ist auf dem Zielsystem belegt" % app["port"])))
            return self._send(200, json.dumps(dict(ok=True, port=app["port"])))
        if u.path == "/api/peer/receive":
            length = int(self.headers.get("Content-Length") or 0)
            if not app or length <= 0 or length > MAX_MOVE + (50 << 20):
                self.close_connection = True
                return self._send(400, json.dumps(dict(error="ungueltige Anfrage oder zu gross")))
            if os.path.exists(os.path.join(APPS_DIR, aid, ".nc_ok")) or running():
                self.close_connection = True
                return self._send(409, json.dumps(dict(error="Zielsystem ist gerade nicht bereit")))
            job = os.urandom(6).hex()
            tmp = os.path.join(TMP_DIR, "move-%s.zip" % job)
            os.makedirs(TMP_DIR, exist_ok=True)
            left = length
            with open(tmp, "wb") as f:
                while left > 0:
                    chunk = self.rfile.read(min(1 << 16, left))
                    if not chunk:
                        break
                    f.write(chunk)
                    left -= len(chunk)
            if left > 0:
                os.remove(tmp)
                return self._send(400, json.dumps(dict(error="Upload unvollstaendig")))
            PEER_JOBS.clear()
            PEER_JOBS[job] = dict(status="running", step="Daten empfangen", msg="")
            origin = dict(name=(q.get("from", [""])[0] or self.client_address[0])[:60], host=self.client_address[0],
                          forward=(q.get("fwd", ["0"])[0] == "1"), ports=q.get("ports", [""])[0][:40],
                          ts=time.strftime("%Y-%m-%d %H:%M"))
            threading.Thread(target=recv_job, args=(job, aid, tmp, origin), daemon=True).start()
            return self._send(200, json.dumps(dict(job=job)))
        return self._send(404, json.dumps(dict(error="nicht gefunden")))

    def _guard(self, post=False):
        """Anmeldung (falls ein Passwort gesetzt ist) und Schutz vor Aufrufen von fremden Webseiten."""
        if not check_auth(self.headers.get("Authorization", "")):
            self.close_connection = True
            data = json.dumps(dict(error="Anmeldung erforderlich")).encode()
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="Netzwerk-Core", charset="UTF-8"')
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return False
        if post:
            org = self.headers.get("Origin")
            if self.headers.get("X-NC-Request") != "1" or (
                    org and urllib.parse.urlparse(org).netloc != (self.headers.get("Host") or "")):
                self.close_connection = True
                self._send(403, json.dumps(dict(error="Anfrage abgelehnt (fremde Herkunft)")))
                return False
        return True

    def _need_pw(self):
        """Zugangsdaten und Konfigurationen gibt es nur, wenn die Statusseite ein Passwort hat."""
        if auth_cfg() is None:
            self.close_connection = True
            self._send(403, json.dumps(dict(error="Dafür muss zuerst ein Passwort für die Statusseite festgelegt werden (Schloss-Symbol oben).", need_password=True)))
            return False
        return True

    def _send(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _send_file(self, f, filename):
        f.seek(0, 2)
        size = f.tell()
        f.seek(0)
        self.send_response(200)
        self.send_header("Content-Type", "application/zip")
        self.send_header("Content-Disposition", 'attachment; filename="%s"' % filename)
        self.send_header("Content-Length", str(size))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        shutil.copyfileobj(f, self.wfile, 1 << 16)

    def _app_id(self):
        q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        aid = q.get("id", [""])[0]
        ok = aid in [a["id"] for a in load_apps()] and os.path.exists(os.path.join(APPS_DIR, aid, ".nc_ok"))
        return (aid if ok else None), q

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path.startswith("/api/peer/"):
            return self._peer_get(path)
        if not self._guard():
            return
        if path in ("/api/backup", "/api/help", "/api/peers", "/api/topology") and not self._need_pw():
            return
        if path == "/api/topology":
            return self._send(200, json.dumps(dict(self=topo_local(), peers=peers_overview())))
        if path == "/api/peers":
            return self._send(200, json.dumps(dict(name=sys_name(), arch=platform.machine(), os=os_kind(),
                                                   version=NC_VERSION, code=my_token(), peers=peers_overview())))
        if path == "/api/files":
            aid, _ = self._app_id()
            if not aid:
                return self._send(404, json.dumps(dict(error="nicht installiert")))
            return self._send(200, json.dumps(files_info(aid)))
        if path == "/api/backup":
            aid, _ = self._app_id()
            if not aid:
                return self._send(404, json.dumps(dict(error="nicht installiert")))
            tf, n = build_zip(aid)
            try:
                return self._send_file(tf, "%s-daten-%s.zip" % (aid, time.strftime("%Y%m%d-%H%M")))
            finally:
                tf.close()
        if path == "/api/icon":
            aid, _ = self._app_id()
            f = find_icon(aid) if aid else ""
            if not f:
                return self._send(404, json.dumps(dict(error="kein Logo")))
            try:
                data = open(f, "rb").read()
            except OSError:
                return self._send(404, json.dumps(dict(error="kein Logo")))
            self.send_response(200)
            self.send_header("Content-Type", ICON_TYPES.get(os.path.splitext(f)[1].lower(), "application/octet-stream"))
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "max-age=300")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; sandbox")
            self.end_headers()
            self.wfile.write(data)
            return
        if path == "/":
            self._send(200, INDEX, "text/html")
        elif path == "/api/status":
            refresh_soon()
            self._send(200, json.dumps(dict(version=NC_VERSION, running=running(), secured=auth_cfg() is not None,
                                            net=net_status(), core=core_status(), host=sys_name(),
                                            arch=platform.machine(), npeers=len(load_peers()),
                                            move=(dict(MOVE, id=MOVE.get("id", "")) if MOVE else None),
                                            apps=all_status())))
        elif path == "/api/help":
            hid = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("id", [""])[0]
            if hid != "homekit":
                return self._send(404, json.dumps(dict(error="keine Hilfe vorhanden")))
            host = (self.headers.get("Host") or "router").rsplit(":", 1)[0]
            self._send(200, json.dumps(help_homekit(host)))
        elif path == "/api/log":
            self._send(200, json.dumps(dict(running=running(), log=read(LOG)[-12000:])))
        else:
            self._send(404, json.dumps(dict(error="nicht gefunden")))

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        if u.path.startswith("/api/peer/"):
            return self._peer_post(u)
        if not self._guard(post=True):
            return
        if u.path in ("/api/restore", "/api/power", "/api/move", "/api/peers/add", "/api/peers/remove") and not self._need_pw():
            return
        if u.path in ("/api/stop", "/api/start"):
            global _restoring
            aid = urllib.parse.parse_qs(u.query).get("id", [""])[0]
            known = [a["id"] for a in load_apps() if os.path.exists(os.path.join(APPS_DIR, a["id"], ".nc_ok"))]
            if aid != "mosquitto" and aid not in known:
                return self._send(404, json.dumps(dict(error="Anwendung nicht installiert")))
            if not svc_for(aid):
                return self._send(404, json.dumps(dict(error="kein Autostart-Dienst gefunden")))
            with _lock:
                if running():
                    return self._send(409, json.dumps(dict(started=False)))
                _restoring = True
            threading.Thread(target=toggle_service, args=(aid, u.path.rsplit("/", 1)[1]), daemon=True).start()
            return self._send(200, json.dumps(dict(started=True)))
        if u.path == "/api/power":
            action = urllib.parse.parse_qs(u.query).get("action", [""])[0]
            if action not in ("reboot", "poweroff"):
                return self._send(400, json.dumps(dict(error="action=reboot|poweroff")))
            power_action(action)
            return self._send(200, json.dumps(dict(started=True)))
        if u.path == "/api/peers/add":
            b = self._json_body()
            host = str((b or {}).get("host", "")).strip()
            code = str((b or {}).get("code", "")).strip()
            try:
                port = int((b or {}).get("port") or 8090)
            except ValueError:
                port = 0
            if not re.fullmatch(r"[A-Za-z0-9._-]{1,100}", host) or not (0 < port < 65536) or len(code) < 32:
                return self._send(400, json.dumps(dict(error="Adresse oder Kopplungscode ungueltig")))
            peer = dict(host=host, port=port, token=code, name=host)
            try:
                st, j = peer_call(peer, "GET", "/api/peer/info", timeout=8)
            except Exception as e:
                return self._send(502, json.dumps(dict(error="Zielsystem nicht erreichbar (%s)" % e)))
            if st != 200:
                return self._send(403, json.dumps(dict(error="Kopplungscode wird nicht akzeptiert")))
            if vtuple(j.get("version", "0")) < MIN_PEER_VERSION:
                return self._send(400, json.dumps(dict(error="Auf dem anderen System muss Netzwerk-Core ab Version 2.0.0 laufen")))
            peer["name"] = j.get("name") or host
            warn = ""
            try:   # Gegenseite einrichten: dort erscheint dieses System ebenfalls als gekoppelt
                st, _ = peer_call(peer, "POST", "/api/peer/register", timeout=8,
                                  body=json.dumps(dict(port=PORT, token=my_token(), name=sys_name())).encode(),
                                  headers={"Content-Type": "application/json"})
                if st != 200:
                    warn = "Das andere System konnte nicht zurueck eingetragen werden."
            except Exception:
                warn = "Das andere System konnte nicht zurueck eingetragen werden."
            with _peers_lock:
                lst = [p for p in load_peers() if p["host"] != host]
                lst.append(peer)
                save_peers(lst)
            return self._send(200, json.dumps(dict(ok=True, name=peer["name"], warn=warn)))
        if u.path == "/api/peers/remove":
            host = urllib.parse.parse_qs(u.query).get("host", [""])[0]
            with _peers_lock:
                save_peers([p for p in load_peers() if p["host"] != host])
            return self._send(200, json.dumps(dict(ok=True)))
        if u.path == "/api/move":
            global _moving
            q = urllib.parse.parse_qs(u.query)
            aid, host = q.get("id", [""])[0], q.get("host", [""])[0]
            forward = q.get("forward", ["0"])[0] == "1"
            known = [a["id"] for a in load_apps() if os.path.exists(os.path.join(APPS_DIR, a["id"], ".nc_ok"))]
            if aid not in known or aid in ("mosquitto",):
                return self._send(404, json.dumps(dict(error="Anwendung nicht installiert")))
            if host not in [p["host"] for p in load_peers()]:
                return self._send(404, json.dumps(dict(error="Zielsystem nicht gekoppelt")))
            with _lock:
                if running():
                    return self._send(409, json.dumps(dict(started=False, error="Es laeuft gerade eine andere Aktion.")))
                _moving = True
                MOVE.clear()
                MOVE.update(id=aid, host=host, status="running", step="Starte ...", msg="")
            threading.Thread(target=do_move, args=(aid, host, forward), daemon=True).start()
            return self._send(200, json.dumps(dict(started=True)))
        if u.path == "/api/move/ack":
            if MOVE.get("status") != "running":
                MOVE.clear()
            return self._send(200, json.dumps(dict(ok=True)))
        if u.path == "/api/moved/clear":
            aid = urllib.parse.parse_qs(u.query).get("id", [""])[0]
            if aid in [a["id"] for a in load_apps()]:
                subprocess.run(["/bin/sh", FWD, "del", aid], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
                try:
                    os.remove(os.path.join(MOVED_DIR, aid + ".json"))
                except OSError:
                    pass
            return self._send(200, json.dumps(dict(ok=True)))
        if u.path == "/api/auth":
            try:
                n = int(self.headers.get("Content-Length") or 0)
                body = json.loads(self.rfile.read(min(n, 4096)).decode("utf-8")) if n > 0 else {}
            except Exception:
                return self._send(400, json.dumps(dict(error="ung\u00fcltige Anfrage")))
            if body.get("remove"):
                try:
                    os.remove(AUTH_FILE)
                except OSError:
                    pass
                _auth_ok.clear()
                return self._send(200, json.dumps(dict(ok=True, secured=False)))
            pw = body.get("password")
            if not isinstance(pw, str) or len(pw) < 8:
                return self._send(400, json.dumps(dict(error="Das Passwort muss mindestens 8 Zeichen lang sein.")))
            set_password(pw)
            return self._send(200, json.dumps(dict(ok=True, secured=True)))
        if u.path == "/api/dhcp":
            mode = urllib.parse.parse_qs(u.query).get("mode", [""])[0]
            if mode not in ("on", "off"):
                return self._send(400, json.dumps(dict(error="mode=on|off")))
            subprocess.Popen(["/bin/sh", NET, "dhcp-" + mode], stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL)
            return self._send(200, json.dumps(dict(started=True)))
        if u.path == "/api/uninstall":
            q = urllib.parse.parse_qs(u.query)
            target = q.get("id", [""])[0]
            mode = "delete" if q.get("data", ["keep"])[0] == "delete" else "keep"
            if target not in [a["id"] for a in load_apps()]:
                return self._send(400, json.dumps(dict(error="unbekannte Anwendung")))
            ok = start_uninstall(target, mode)
            return self._send(200 if ok else 409, json.dumps(dict(started=ok)))
        if u.path == "/api/restart":
            aid = urllib.parse.parse_qs(u.query).get("id", [""])[0]
            known = [a["id"] for a in load_apps() if os.path.exists(os.path.join(APPS_DIR, a["id"], ".nc_ok"))]
            if aid != "mosquitto" and aid not in known:
                return self._send(404, json.dumps(dict(error="Anwendung nicht installiert")))
            if not svc_for(aid):
                return self._send(404, json.dumps(dict(error="kein Autostart-Dienst gefunden")))
            with _lock:
                if running():
                    return self._send(409, json.dumps(dict(started=False)))
                _restoring = True
            threading.Thread(target=restart_service, args=(aid,), daemon=True).start()
            return self._send(200, json.dumps(dict(started=True)))
        if u.path == "/api/restore":
            aid, q = self._app_id()
            length = int(self.headers.get("Content-Length") or 0)
            if not aid:
                self.close_connection = True
                return self._send(404, json.dumps(dict(error="Anwendung nicht installiert")))
            if length <= 0 or length > MAX_UPLOAD:
                self.close_connection = True
                return self._send(413, json.dumps(dict(error="Datei leer oder gr\u00f6\u00dfer als %d MB" % (MAX_UPLOAD >> 20))))
            with _lock:
                if running():
                    self.close_connection = True
                    return self._send(409, json.dumps(dict(error="Es l\u00e4uft gerade eine andere Aktion.")))
                _restoring = True
            tmp = os.path.join(TMP_DIR, "upload-%d.bin" % os.getpid())
            try:
                os.makedirs(TMP_DIR, exist_ok=True)
                left = length
                with open(tmp, "wb") as f:
                    while left > 0:
                        chunk = self.rfile.read(min(1 << 16, left))
                        if not chunk:
                            break
                        f.write(chunk)
                        left -= len(chunk)
                if left > 0:
                    return self._send(400, json.dumps(dict(error="Upload unvollst\u00e4ndig")))
                with open(tmp, "rb") as f:
                    is_zip = f.read(4) == b"PK\x03\x04"
                if is_zip:
                    code, res = restore_zip(aid, tmp)
                else:
                    code, res = restore_file(aid, tmp, q.get("name", [""])[0])
                return self._send(code, json.dumps(res))
            except Exception as e:
                return self._send(500, json.dumps(dict(error=str(e))))
            finally:
                _restoring = False
                try:
                    os.remove(tmp)
                except OSError:
                    pass
        if u.path == "/api/selfupdate":
            ok = start_selfupdate()
            return self._send(200 if ok else 409, json.dumps(dict(started=ok)))
        if u.path != "/api/update":
            return self._send(404, json.dumps(dict(error="nicht gefunden")))
        target = urllib.parse.parse_qs(u.query).get("id", ["all"])[0]
        ids = [a["id"] for a in load_apps()]
        if target != "all" and target not in ids:
            return self._send(400, json.dumps(dict(error="unbekannte Anwendung")))
        ok = start_update(target)
        self._send(200 if ok else 409, json.dumps(dict(started=ok)))


if __name__ == "__main__":
    threading.Thread(target=refresher, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
NC_CORE_EOF

# ---------------------------------------------------------------------------
# JavaScript-Ersatz fuer native Node-Module (der Router hat keinen C-Compiler).
# hap-nodejs (HomeKit2MQTT) braucht ed25519-hap und curve25519-n; beide werden
# hier mit tweetnacl nachgebildet (getestet gegen RFC 8032 / RFC 7748 und eine
# echte HomeKit-Kopplung mit hap-controller).
# ---------------------------------------------------------------------------
mkdir -p "$BASE/shims/ed25519-hap" "$BASE/shims/curve25519-n"
cat > "$BASE/shims/ed25519-hap/index.js" <<'NC_SHIM_ED_EOF'
'use strict';
// Reiner JavaScript-Ersatz fuer das native Modul "ed25519-hap" (Netzwerk-Core).
// Gleiche Schnittstelle: MakeKeypair(seed), Sign(msg, seed|privateKey|keyPair), Verify(msg, sig, pub)
// Der Router hat keinen C-Compiler, daher kommt tweetnacl (pures JS) zum Einsatz.
const nacl = require('tweetnacl');

const u8 = (b) => new Uint8Array(b.buffer, b.byteOffset, b.length);
const buf = (u) => Buffer.from(u.buffer, u.byteOffset, u.length);

function MakeKeypair(seed) {
    if (!Buffer.isBuffer(seed) || seed.length !== 32) {
        throw new Error('MakeKeypair requires a 32 byte buffer');
    }
    const kp = nacl.sign.keyPair.fromSeed(u8(seed));
    return {publicKey: buf(kp.publicKey), privateKey: buf(kp.secretKey)};
}

function Sign(message, key) {
    if (!Buffer.isBuffer(message) || key === undefined || key === null) {
        throw new Error('Sign requires (Buffer, {Buffer(32 or 64) | keyPair object})');
    }
    let secret;
    if (Buffer.isBuffer(key) && key.length === 32) {
        secret = nacl.sign.keyPair.fromSeed(u8(key)).secretKey;
    } else if (Buffer.isBuffer(key) && key.length === 64) {
        secret = u8(key);
    } else if (typeof key === 'object' && Buffer.isBuffer(key.privateKey)) {
        secret = key.privateKey.length === 32 ?
            nacl.sign.keyPair.fromSeed(u8(key.privateKey)).secretKey : u8(key.privateKey);
    } else {
        throw new Error('Sign requires (Buffer, {Buffer(32 or 64) | keyPair object})');
    }
    return buf(nacl.sign.detached(u8(message), secret));
}

function Verify(message, signature, publicKey) {
    if (!Buffer.isBuffer(message) || !Buffer.isBuffer(signature) || !Buffer.isBuffer(publicKey) ||
        signature.length !== 64 || publicKey.length !== 32) {
        throw new Error('Verify requires (Buffer, Buffer(64), Buffer(32)');
    }
    try {
        return nacl.sign.detached.verify(u8(message), u8(signature), u8(publicKey));
    } catch (err) {
        return false;
    }
}

module.exports = {MakeKeypair, Sign, Verify};
NC_SHIM_ED_EOF
cat > "$BASE/shims/ed25519-hap/package.json" <<'NC_SHIM_EDP_EOF'
{"name":"ed25519-hap","version":"0.0.5-js","main":"index.js","dependencies":{"tweetnacl":"1.0.3"}}
NC_SHIM_EDP_EOF
cat > "$BASE/shims/curve25519-n/index.js" <<'NC_SHIM_CV_EOF'
'use strict';
// Reiner JavaScript-Ersatz fuer das native Modul "curve25519-n" (Netzwerk-Core).
// X25519 ueber tweetnacl - gleiche Schnittstelle wie das Original.
const crypto = require('crypto');
const nacl = require('tweetnacl');

const u8 = (b) => new Uint8Array(b.buffer, b.byteOffset, b.length);
const buf = (u) => Buffer.from(u.buffer, u.byteOffset, u.length);

function makeSecretKey(mysecret) {
    if (!Buffer.isBuffer(mysecret)) { throw new Error('mysecret must be a Buffer'); }
    if (mysecret.length !== 32) { throw new Error('mysecret must be 32 bytes long'); }
    // hap-nodejs 0.4.x uebergibt einen LEEREN Puffer und nutzt ihn danach als geheimen
    // Schluessel (Rueckgabewert wird ignoriert). Deshalb: Puffer in-place befuellen,
    // falls er nur Nullen enthaelt, danach in-place klemmen und zurueckgeben.
    if (mysecret.every((x) => x === 0)) { crypto.randomFillSync(mysecret); }
    mysecret[0] &= 248;
    mysecret[31] &= 127;
    mysecret[31] |= 64;
    return mysecret;
}

function derivePublicKey(mysecret) {
    if (mysecret.length !== 32) { throw new Error('mysecret must be 32 bytes long'); }
    return buf(nacl.scalarMult.base(u8(mysecret)));
}

function deriveSharedSecret(mysecret, hispublic) {
    if (mysecret.length !== 32) { throw new Error('mysecret must be 32 bytes long'); }
    if (hispublic.length !== 32) { throw new Error('hispublic must be 32 bytes long'); }
    return buf(nacl.scalarMult(u8(mysecret), u8(hispublic)));
}

module.exports = {makeSecretKey, derivePublicKey, deriveSharedSecret};
NC_SHIM_CV_EOF
cat > "$BASE/shims/curve25519-n/package.json" <<'NC_SHIM_CVP_EOF'
{"name":"curve25519-n","version":"1.2.1-js","main":"index.js","dependencies":{"tweetnacl":"1.0.3"}}
NC_SHIM_CVP_EOF

# Linux-Schicht fuer das NAS-Dashboard
cat > "$BASE/bin/nc-nas.py" <<'NC_NAS_EOF'
# Netzwerk-Core: Linux-Schicht fuer das NAS-Dashboard-MK1 (das Programm selbst bleibt unveraendert).
# Start im Programmordner der App. Freigebbar sind nur eingehaengte Datenlaufwerke, nie das System.
import hashlib
import os
import secrets
import shutil
import subprocess
import sys
import time
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent
KENNWORT = BASE / "nas-kennwort.txt"
sys.path.insert(0, os.getcwd())

import app  # noqa: E402
from nas.fehler import NasFehler  # noqa: E402
from nas.kern import Nas  # noqa: E402

ORTE = ("/mnt/", "/media/", "/run/media/", "/tmp/mountd/", "/srv/", "/data/")
TYPEN = {"ext2", "ext3", "ext4", "vfat", "exfat", "ntfs", "ntfs3", "fuseblk", "btrfs", "xfs", "f2fs", "hfsplus"}


def klartext(s):
    for alt, neu in (("\\040", " "), ("\\011", "\t"), ("\\012", "\n"), ("\\134", "\\")):
        s = s.replace(alt, neu)
    return s


def einhaengungen():
    """[(Geraet, Einhaengepunkt, Dateisystem)] - nur Datenlaufwerke."""
    system = set()
    for p in ("/", "/overlay", "/rom", "/boot"):
        try:
            system.add(os.stat(p).st_dev)
        except OSError:
            pass
    gefunden = {}
    with open("/proc/mounts", encoding="utf-8", errors="replace") as f:
        for zeile in f:
            teile = zeile.split()
            if len(teile) < 3:
                continue
            geraet, ort, art = klartext(teile[0]), klartext(teile[1]), teile[2]
            gefunden.pop(ort, None)          # spaeter Eingehaengtes verdeckt Frueheres
            if not geraet.startswith("/dev/") or art not in TYPEN or not (ort + "/").startswith(ORTE):
                continue
            try:
                if os.stat(ort).st_dev in system:
                    continue
            except OSError:
                continue
            gefunden[ort] = (geraet, ort, art)
    return list(gefunden.values())


class Linux:
    demo = False

    def __init__(self):
        self.merker = (0, {}, {})

    def angaben(self):
        """({Geraet: UUID}, {Geraet: Name}), kurz zwischengespeichert."""
        zeit, uuids, namen = self.merker
        if time.time() - zeit < 5:
            return uuids, namen
        uuids, namen = {}, {}
        for ordner, ziel in (("/dev/disk/by-uuid", uuids), ("/dev/disk/by-label", namen)):
            try:
                for n in os.listdir(ordner):
                    ziel[os.path.realpath(os.path.join(ordner, n))] = n.replace("\\x20", " ")
            except OSError:
                pass
        if shutil.which("block"):            # OpenWrt
            try:
                aus = subprocess.run(["block", "info"], capture_output=True, text=True, timeout=10).stdout
            except (OSError, subprocess.SubprocessError):
                aus = ""
            for zeile in aus.splitlines():
                geraet, _, rest = zeile.partition(":")
                for schluessel, ziel in (('UUID="', uuids), ('LABEL="', namen)):
                    i = rest.find(" " + schluessel)
                    if i >= 0:
                        ziel[os.path.realpath(geraet)] = rest[i + 1 + len(schluessel):].split('"')[0]
        self.merker = (time.time(), uuids, namen)
        return uuids, namen

    def _id(self, geraet, art):
        uuid = self.angaben()[0].get(os.path.realpath(geraet))
        return hashlib.sha1((uuid or f"{geraet} {art}").encode()).hexdigest()[:8].upper()

    def laufwerke(self):
        ergebnis = []
        for geraet, ort, art in einhaengungen():
            try:
                platz = shutil.disk_usage(ort)
            except OSError:
                continue
            ergebnis.append({
                "wurzel": ort.rstrip("/") + "/", "kurz": ort, "id": self._id(geraet, art),
                "name": self.angaben()[1].get(os.path.realpath(geraet)) or os.path.basename(ort),
                "dateisystem": art, "art": "Datenträger", "gesamt": platz.total, "frei": platz.free,
                "system": False})
        return ergebnis

    def kennung(self, wurzel):
        ort = wurzel.rstrip("/")
        for geraet, punkt, art in einhaengungen():
            if punkt == ort:
                return self._id(geraet, art)
        return None

    def autostart(self, setzen=None):
        if setzen is False:
            raise NasFehler("Den Autostart steuert der Netzwerk-Core (Dienst dort stoppen).")
        return True


class Os:
    """app.py laesst den Echtbetrieb nur bei os.name == 'nt' zu."""
    name = "nt"

    def __getattr__(self, was):
        return getattr(os, was)


_admin_setzen = Nas.admin_setzen
_uebersicht = Nas.uebersicht


def admin_setzen(self, kennwort):
    _admin_setzen(self, kennwort)
    try:                                     # Erstkennwort geaendert: Zettel weg
        if KENNWORT.is_file() and KENNWORT.read_text().strip() != kennwort:
            KENNWORT.unlink()
    except OSError:
        pass


def uebersicht(self):
    u = _uebersicht(self)
    for f in u["freigaben"]:
        f["anzeige"] = f["anzeige"].replace("\\", "/")
    return u


def erstkennwort(nas):
    """Die Einrichtung geht sonst nur am Rechner selbst - ohne Bildschirm unmoeglich."""
    if nas.konfig["admin"]:
        return
    kennwort = secrets.token_urlsafe(12)
    fd = os.open(KENNWORT, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(kennwort + "\n")
    nas.admin_setzen(kennwort)
    print(f"Erstkennwort fuer die Verwaltung steht in {KENNWORT}", flush=True)


class NasLinux(Nas):
    def __init__(self, *args):
        super().__init__(*args)
        if not self.system.demo:
            erstkennwort(self)


if __name__ == "__main__":
    Nas.admin_setzen = admin_setzen
    Nas.uebersicht = uebersicht
    app.Windows, app.Nas, app.os = Linux, NasLinux, Os()
    sys.exit(app.main())
NC_NAS_EOF

# ---------------------------------------------------------------------------
# Netzwerk: Brume 2 als reiner Netzwerkteilnehmer (kein Routing)
#   nc-network.sh bridge                      LAN- und WAN-Port in eine Bridge, IP per DHCP
#   nc-network.sh dhcp-on [IP/CIDR] [GW] [DNS]  Router wird DHCP-Server (feste IP)
#   nc-network.sh dhcp-off                    zurueck zum DHCP-Client
#   nc-network.sh status | restore            Anzeige / Originalzustand wiederherstellen
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-network.sh" <<'NC_NET_EOF'
#!/bin/sh
BASE=/root/Netzwerk-Core
BK="$BASE/backup"
log() { echo "[$(date '+%F %T')] $*"; }

find_bridge() {
    for s in $(uci show network 2>/dev/null | sed -n 's/^\(network\.[^.=]*\)=device$/\1/p'); do
        [ "$(uci -q get "$s.name")" = "br-lan" ] && { echo "$s"; return; }
    done
}
wan_dev() {
    d=$(uci -q get network.wan.device); [ -n "$d" ] || d=$(uci -q get network.wan.ifname)
    echo "$d"
}
jget() { jsonfilter -s "$1" -e "$2" 2>/dev/null; }

apply_delayed() {   # Netzwerk im Hintergrund neu starten (SSH-Sitzung kann dabei abreissen)
    uci commit network; uci commit dhcp
    ( sleep 3; /etc/init.d/network restart; sleep 8; /etc/init.d/dnsmasq restart; /etc/init.d/firewall reload ) >/dev/null 2>&1 &
}

set_alias() {   # feste Notfalladresse, falls im Netz kein DHCP-Server existiert
    fb=$(cat "$BK/fallback_ip" 2>/dev/null); [ -n "$fb" ] || fb=192.168.8.1
    uci set network.lanalias=interface
    uci set network.lanalias.proto=static
    uci set network.lanalias.device='@lan'
    uci set network.lanalias.ipaddr="$fb/24"
}

do_bridge() {
    mkdir -p "$BK"
    for f in network dhcp firewall; do [ -f "$BK/$f.orig" ] || cp "/etc/config/$f" "$BK/$f.orig"; done
    wd=$(wan_dev); br=$(find_bridge)
    [ -n "$wd" ] || { log "FEHLER: WAN-Port nicht gefunden - nichts geaendert"; return 1; }
    [ -n "$br" ] || { log "FEHLER: br-lan nicht gefunden - nichts geaendert"; return 1; }

    # Notfalladresse waehlen (nicht im Netz des Uplinks)
    wanip=$(jget "$(ubus call network.interface.wan status 2>/dev/null)" '@["ipv4-address"][0].address')
    fb=192.168.8.1; case "$wanip" in 192.168.8.*) fb=192.168.88.1 ;; esac
    echo "$fb" > "$BK/fallback_ip"

    log "WAN-Port ($wd) wird in die Bridge $br aufgenommen"
    uci -q del_list "$br.ports=$wd"; uci add_list "$br.ports=$wd"
    uci set "$br.stp=1"                    # Schutz gegen Schleifen, wenn beide Ports im selben Netz haengen
    uci -q delete network.wan; uci -q delete network.wan6
    uci set network.lan.proto=dhcp
    for o in ipaddr netmask gateway dns ip6assign ip6hint ip6addr; do uci -q delete "network.lan.$o"; done
    set_alias
    uci set dhcp.lan.ignore=1              # kein eigener DHCP-Server
    uci set dhcp.lan.dhcpv6=disabled; uci set dhcp.lan.ra=disabled
    uci -q delete dhcp.lan.dhcp_option
    apply_delayed
    log "Bridge-Modus aktiv. Der Router holt sich seine IP per DHCP (Hostname: $(uci -q get system.@system[0].hostname)). Notfalladresse: $fb"
}

do_dhcp_on() {
    j=$(ubus call network.interface.lan status 2>/dev/null)
    ip="$1"
    if [ -z "$ip" ]; then
        a=$(jget "$j" '@["ipv4-address"][0].address'); m=$(jget "$j" '@["ipv4-address"][0].mask')
        [ -n "$a" ] && ip="$a/$m"
    fi
    [ -n "$ip" ] || ip=$(uci -q get network.lanalias.ipaddr)
    [ -n "$ip" ] || ip=192.168.8.1/24
    case "$ip" in */*) ;; *) ip="$ip/24" ;; esac
    gw="$2"; [ -n "$gw" ] || gw=$(jget "$j" '@.route[@.target="0.0.0.0"].nexthop')
    dns="$3"; [ -n "$dns" ] || dns=$(jget "$j" '@["dns-server"][0]'); [ -n "$dns" ] || dns="$gw"

    log "DHCP-Server an: Router-IP $ip, Gateway ${gw:-keins}, DNS ${dns:-keins}"
    uci set network.lan.proto=static
    uci set network.lan.ipaddr="$ip"
    uci -q delete network.lan.gateway; uci -q delete network.lan.dns
    [ -n "$gw" ] && uci set network.lan.gateway="$gw"
    [ -n "$dns" ] && uci add_list network.lan.dns="$dns"
    uci -q delete network.lanalias
    uci set dhcp.lan.ignore=0
    uci set dhcp.lan.start="${NC_DHCP_START:-100}"; uci set dhcp.lan.limit="${NC_DHCP_LIMIT:-100}"
    uci -q delete dhcp.lan.dhcp_option
    [ -n "$gw" ] && uci add_list dhcp.lan.dhcp_option="3,$gw"
    [ -n "$dns" ] && uci add_list dhcp.lan.dhcp_option="6,$dns"
    apply_delayed
}

do_dhcp_off() {
    log "DHCP-Server aus, Router holt sich die IP wieder per DHCP"
    uci set network.lan.proto=dhcp
    for o in ipaddr netmask gateway dns; do uci -q delete "network.lan.$o"; done
    set_alias
    uci set dhcp.lan.ignore=1
    uci -q delete dhcp.lan.dhcp_option
    apply_delayed
}

do_restore() {
    [ -f "$BK/network.orig" ] || { log "Kein Backup vorhanden"; return 1; }
    for f in network dhcp firewall; do cp "$BK/$f.orig" "/etc/config/$f"; done
    ( sleep 3; /etc/init.d/network restart; /etc/init.d/dnsmasq restart; /etc/init.d/firewall reload ) >/dev/null 2>&1 &
    log "Originalkonfiguration (Router-Modus) wird wiederhergestellt"
}

do_status() {
    echo "Modus:        $(uci -q get network.lan.proto)"
    echo "DHCP-Server:  $([ "$(uci -q get dhcp.lan.ignore)" = 1 ] && echo aus || echo an)"
    echo "Bridge-Ports: $(uci -q get "$(find_bridge).ports")"
    echo "IP:           $(jget "$(ubus call network.interface.lan status 2>/dev/null)" '@["ipv4-address"][0].address')"
}

case "$1" in
    bridge)   do_bridge ;;
    dhcp-on)  shift; do_dhcp_on "$@" ;;
    dhcp-off) do_dhcp_off ;;
    restore)  do_restore ;;
    status)   do_status ;;
    *) echo "Aufruf: $0 bridge | dhcp-on [IP/CIDR] [GATEWAY] [DNS] | dhcp-off | status | restore"; exit 1 ;;
esac
NC_NET_EOF

# ---------------------------------------------------------------------------
# Haupt-Installation (laeuft jetzt und notfalls beim naechsten Start nochmal)
# ---------------------------------------------------------------------------
cat > "$BASE/bin/nc-install.sh" <<'NC_INSTALL_EOF'
#!/bin/sh
. /root/Netzwerk-Core/bin/nc-lib.sh
LOCK=/tmp/nc-install.lock
mkdir "$LOCK" 2>/dev/null || { echo "Installation laeuft bereits."; exit 0; }
trap 'rmdir "$LOCK"' EXIT

main() {
    log "Netzwerk-Core Installation gestartet"

    # 1) Internet abwarten (bis 15 Minuten)
    i=0
    until ping -c1 -W3 github.com >/dev/null 2>&1; do
        i=$((i+1)); [ $i -ge 90 ] && { log "Kein Internet - Installation wird beim naechsten Start fortgesetzt."; return 1; }
        [ $((i % 6)) -eq 1 ] && log "Warte auf Internet ..."
        sleep 10
    done

    # 2) Pakete
    if [ "$NC_OS" = linux ]; then
        nc_pkgs_linux || return 1
    else
    n=0
    until opkg update; do
        n=$((n+1)); [ $n -ge 5 ] && { log "opkg update fehlgeschlagen"; return 1; }
        sleep 10
    done
    for p in nano curl ca-bundle ca-certificates python3 python3-pip python3-openssl; do
        opkg list-installed | grep -q "^$p " || opkg install "$p" || log "WARNUNG: Paket $p nicht installierbar"
    done
    if ! opkg list-installed | grep -q "^mosquitto"; then
        opkg install mosquitto-nossl mosquitto-client-nossl \
            || opkg install mosquitto-ssl mosquitto-client-ssl \
            || log "WARNUNG: mosquitto nicht installierbar"
    fi
    command -v python3 >/dev/null || { log "FEHLER: python3 fehlt"; return 1; }
    command -v curl >/dev/null || { log "FEHLER: curl fehlt"; return 1; }
    # aeltere pip-Versionen (OpenWrt 21.02) finden sonst keine fertigen Pakete
    python3 -m pip install --no-cache-dir --disable-pip-version-check --upgrade pip >/dev/null 2>&1 \
        || log "WARNUNG: pip-Update fehlgeschlagen"
    fi

    # 3) Zeitzone (Apps nutzen Router-Zeit)
    if [ "$NC_OS" = openwrt ] && { [ "$(uci -q get system.@system[0].zonename)" = "UTC" ] || [ -z "$(uci -q get system.@system[0].zonename)" ]; }; then
        uci set system.@system[0].zonename='Europe/Berlin'
        uci set system.@system[0].timezone='CET-1CEST,M3.5.0,M10.5.0/3'
        uci commit system
        /etc/init.d/system reload 2>/dev/null
    fi

    # 4) Mosquitto
    if [ "$NC_OS" = linux ]; then
        nc_mosquitto_linux
    else
    mkdir -p /etc/mosquitto/data
    chown mosquitto:mosquitto /etc/mosquitto/data 2>/dev/null
    cat > /etc/mosquitto/mosquitto.conf <<MQ_EOF
listener 1883 0.0.0.0
allow_anonymous true
persistence true
persistence_location /etc/mosquitto/data/
autosave_interval 1800
log_dest syslog
MQ_EOF
    /etc/init.d/mosquitto enable
    /etc/init.d/mosquitto restart
    fi

    # 5) Anwendungen: nichts wird automatisch installiert. Bereits vorhandene Dienste (Brume) werden
    #    uebernommen; alles Weitere installierst du auf der Statusseite ("Nicht installierte Dienste").
    #    Optional beim ersten Aufruf: NC_INSTALL_APPS="bosch energie" sh netzwerk-core-install.sh
    for id in $(active_ids); do adopt_app "$id" >/dev/null 2>&1 && log "Vorhandenen Dienst uebernommen: $id"; done
    for id in ${NC_INSTALL_APPS:-}; do deploy_app "$id" || log "Anwendung $id uebersprungen (siehe oben)"; done

    # 6) Statusseite (Init-Skript /etc/init.d/nc-core wird vom Hauptskript angelegt)
    "$INITD/nc-core" enable
    "$INITD/nc-core" restart
    nc_fw_open 8090

    touch "$BASE/.installed"
    sync
    "$INITD/nc-firstrun" disable 2>/dev/null
    if [ "$NC_OS" = linux ]; then
        ip=$(hostname -I 2>/dev/null | awk '{print $1}'); [ -n "$ip" ] || ip="<IP-dieses-Rechners>"
    else
        ip=$(uci -q get network.lan.ipaddr); [ -n "$ip" ] || ip=192.168.8.1
    fi
    log "FERTIG. Statusseite: http://$ip:8090/"

    # 7) Netzwerk zuletzt umstellen (Verbindung kann dabei kurz abreissen)
    if [ "$NC_OS" = openwrt ] && [ "${NC_SKIP_NETWORK:-0}" != "1" ] && [ ! -f "$BASE/.net_done" ]; then
        touch "$BASE/.net_done"
        log "Stelle Netzwerk auf Bridge-Modus um (LAN+WAN = Netzwerkteilnehmer, kein Routing) ..."
        /bin/sh "$BASE/bin/nc-network.sh" bridge
        log "Danach: IP des Routers (Hostname GL-MT2500) in der DHCP-Liste deines Hauptrouters nachsehen: http://<IP>:8090/"
    fi
}

{ main; } 2>&1 | tee -a "$BASE/install.log"
NC_INSTALL_EOF

chmod +x "$BASE"/bin/*.sh

# ---------------------------------------------------------------------------
# Autostart der Statusseite (auch im Update-Modus erneuert)
# ---------------------------------------------------------------------------
if [ "$NC_OS" = linux ]; then
    . "$BASE/bin/nc-lib.sh"
    # Selbstheilung (einmal pro Systemstart): ist nc-core.py abgeschnitten/leer, aus der Skriptkopie neu erzeugen
    cat > "$BASE/bin/nc-core-prestart.sh" <<NC_PRE_EOF
#!/bin/sh
if ! grep -q '^if __name__' $BASE/bin/nc-core.py 2>/dev/null && [ -f $BASE/netzwerk-core-install.sh ] && [ ! -f /tmp/nc-heal-tried ]; then
    touch /tmp/nc-heal-tried
    NC_HEAL=1 NC_SELF_UPDATE=1 NC_SKIP_NETWORK=1 /bin/sh $BASE/netzwerk-core-install.sh >> $BASE/heal.log 2>&1
fi
exit 0
NC_PRE_EOF
    chmod +x "$BASE/bin/nc-core-prestart.sh"
    nc_unit_write nc-core "Netzwerk-Core Statusseite" "/usr/bin/python3 $BASE/bin/nc-core.py" "Environment=NC_PORT=8090 NC_BASE=$BASE NC_INITD=$INITD
ExecStartPre=/bin/sh $BASE/bin/nc-core-prestart.sh
TimeoutStartSec=600"
else
cat > /etc/init.d/nc-core <<CORE_EOF
#!/bin/sh /etc/rc.common
START=96
STOP=10
USE_PROCD=1
start_service() {
    # Selbstheilung: ist nc-core.py nach einem unsauberen Neustart abgeschnitten/leer,
    # wird es aus der gemerkten Skriptkopie neu erzeugt (einmal pro Systemstart)
    if ! grep -q '^if __name__' $BASE/bin/nc-core.py 2>/dev/null && [ -f $BASE/netzwerk-core-install.sh ] && [ ! -f /tmp/nc-heal-tried ]; then
        touch /tmp/nc-heal-tried
        ( sleep 5; NC_HEAL=1 NC_SELF_UPDATE=1 NC_SKIP_NETWORK=1 /bin/sh $BASE/netzwerk-core-install.sh >> $BASE/heal.log 2>&1; /etc/init.d/nc-core restart ) >/dev/null 2>&1 &
        return 0
    fi
    procd_open_instance
    procd_set_param command /usr/bin/python3 $BASE/bin/nc-core.py
    procd_set_param env NC_PORT=8090 NC_BASE=$BASE
    procd_set_param respawn 3600 5 0
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}
CORE_EOF
chmod +x /etc/init.d/nc-core
fi
sync


# ---------------------------------------------------------------------------
# Update-Modus: nur Hilfsskripte/Statusseite erneuern, neue Apps nachinstallieren
# (Netzwerk, Mosquitto-Konfiguration und App-Daten bleiben unberuehrt)
# ---------------------------------------------------------------------------
if [ "$SELF_UPDATE" = "1" ]; then
    . "$BASE/bin/nc-lib.sh"
    log "Update-Modus: Hilfsskripte und Statusseite erneuert"
    # neue Dienste werden nicht mehr automatisch installiert; nur noch vorhandene (Brume) uebernommen
    for id in $([ "$NC_HEAL" = "1" ] || active_ids); do
        if [ ! -f "$BASE/apps/$id/.nc_ok" ] && adopt_app "$id" >/dev/null 2>&1; then
            log "Vorhandenen Dienst uebernommen: $id"
        fi
    done
    # Fehlende Python-Module (webbrowser) ersetzen; bestehende Startskripte anpassen
    ensure_pyshims
    for rs in "$BASE"/run/*.sh; do
        [ -f "$rs" ] || continue
        grep -q 'pyshims' "$rs" && continue
        if grep -q 'PYTHONPATH=' "$rs"; then
            sed -i "s#PYTHONPATH=\"\([^\"]*\)\"#PYTHONPATH=\"\1:$BASE/pyshims\"#" "$rs"
            rid=$(basename "$rs" .sh)
            is_stopped "$rid" || nc_listen | grep -q ":$(app_field "$rid" 4) " || { log "Starte $rid neu (Python-Ersatzmodule)"; "$INITD/nc-$rid" restart >/dev/null 2>&1; }
        fi
    done
    # Anwendungen mit Port in der Konfigurationsdatei: Port setzen (8080 kollidiert mit der Router-Oberflaeche)
    for pid_ in $PORT_CFG_IDS; do
        [ -f "$BASE/apps/$pid_/.nc_ok" ] || continue
        wd=$(cat "$BASE/apps/$pid_/.nc_workdir" 2>/dev/null); [ -n "$wd" ] || wd="$BASE/apps/$pid_"
        if [ "$(set_app_port "$pid_" "$wd" "$(app_field "$pid_" 4)")" = "changed" ]; then
            log "$pid_: Port auf $(app_field "$pid_" 4) umgestellt"
            is_stopped "$pid_" || "$INITD/nc-$pid_" restart >/dev/null 2>&1
        fi
    done
    "$INITD/nc-core" enable 2>/dev/null
    sync
    exit 0
fi

# ---------------------------------------------------------------------------
# Selbstinstallation beim Start, solange nicht abgeschlossen
# ---------------------------------------------------------------------------
if [ "$NC_OS" = linux ]; then
    . "$BASE/bin/nc-lib.sh"
    cat > /etc/systemd/system/nc-firstrun.service <<'NC_FIRSTU_EOF'
[Unit]
Description=Netzwerk-Core Erstinstallation fortsetzen
After=network-online.target
Wants=network-online.target
ConditionPathExists=!/root/Netzwerk-Core/.installed

[Service]
Type=oneshot
ExecStart=/bin/sh /root/Netzwerk-Core/bin/nc-install.sh
TimeoutStartSec=infinity

[Install]
WantedBy=multi-user.target
NC_FIRSTU_EOF
    nc_wrapper nc-firstrun
    systemctl daemon-reload >/dev/null 2>&1
    systemctl enable nc-firstrun.service >/dev/null 2>&1
else
cat > /etc/init.d/nc-firstrun <<'NC_FIRST_EOF'
#!/bin/sh /etc/rc.common
START=99
start() {
    [ -f /root/Netzwerk-Core/.installed ] || ( /bin/sh /root/Netzwerk-Core/bin/nc-install.sh >/dev/null 2>&1 & )
}
NC_FIRST_EOF
chmod +x /etc/init.d/nc-firstrun
/etc/init.d/nc-firstrun enable
fi

echo "Starte Installation (Log: $BASE/install.log) ..."
exec /bin/sh "$BASE/bin/nc-install.sh"
