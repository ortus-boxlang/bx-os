#!/usr/bin/env bash
# `bxos security firewall|profile|exposure|traffic` with a fake firewall-cmd, nmcli, ss, ps, sudo, pacman and systemctl. Usage: security-firewall-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/fw" "$tmp/home/.config" "$tmp/sysd"; export LOG="$tmp/log"; : > "$LOG"
stub_sudo_log
stub bxos 'echo "bxos $*" >> "$LOG"'
stub_id
stub pacman 'echo "pacman $*" >> "$LOG"; case "$1" in -Q) exit 1 ;; esac'
stub systemctl 'echo "systemctl $*" >> "$LOG"; if [[ "$1" == is-active ]]; then for u in "$@"; do [[ "$u" == ufw.service ]] && exit "${UFW:-3}"; done; exit 3; fi; exit 0'
# firewall-cmd: home is the active zone (wlan0) with ssh, mdns and 8080/tcp; FW_RUNNING=0 makes it stopped
cat > "$tmp/fw/firewall-cmd" <<'FAKE'
#!/usr/bin/env bash
echo "firewall-cmd $*" >> "$LOG"
if [[ "${FW_RUNNING:-1}" != 1 ]]; then echo "not running"; exit 252; fi
# FW_DENY=1: polkit refuses every read but --state (a normal user on a server-style policy)
if [[ "${FW_DENY:-0}" == 1 && "$*" != --state ]]; then echo "Authorization failed." >&2; exit 11; fi
zone() { printf '%s%s\n  target: %s\n  interfaces: %s\n  sources: \n  services: %s\n  ports: %s\n  protocols: \n\n' "$1" "$2" "$3" "$4" "$5" "$6"; }
case "$*" in
	--state) echo running ;;
	--get-default-zone) echo public ;;
	--get-active-zones) printf 'home\n  interfaces: wlan0\n' ;;
	--get-zones) echo "block dmz drop external home internal public trusted work" ;;
	"--zone=home --list-all") zone home " (active)" default wlan0 "mdns ssh" "8080/tcp" ;;
	"--zone=public --list-all") zone public "" default "" "dhcpv6-client" "" ;;
	--list-all-zones) zone home " (active)" default wlan0 "mdns ssh" "8080/tcp"; zone public "" default "" "dhcpv6-client" ""; zone drop "" DROP "" "" "" ;;
	--info-service=ssh) printf 'ssh\n  ports: 22/tcp\n' ;;
	--info-service=mdns) printf 'mdns\n  ports: 5353/udp\n' ;;
	*--add-port*|*--remove-port*|*--set-default-zone*) echo success ;;
	*) echo "unknown: $*" >&2; exit 2 ;;
esac
FAKE
chmod +x "$tmp/fw/firewall-cmd"
cat > "$tmp/bin/nmcli" <<'FAKE'
#!/usr/bin/env bash
echo "nmcli $*" >> "$LOG"
case "$*" in
	"-t -f NAME,TYPE connection show") printf 'HomeNet:802-11-wireless\nCafe Wifi:802-11-wireless\nWired:802-3-ethernet\n' ;;
	"-t -g 802-11-wireless.ssid connection show Cafe Wifi") echo "CafeSSID" ;;
	"-t -g 802-11-wireless.ssid connection show HomeNet") echo "HomeNet" ;;
	"-t -f NAME,TYPE,DEVICE connection show --active") [[ "${NOCONN:-0}" == 1 ]] && printf 'lo:loopback:lo\n' || printf 'lo:loopback:lo\nHomeNet:802-11-wireless:wlan0\n' ;;
	"connection modify"*|"connection up"*) ;;
	*) exit 10 ;;
esac
FAKE
cat > "$tmp/bin/ss" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
	-ltnpH) cat <<'S'
LISTEN 0      4096       127.0.0.1:631        0.0.0.0:*    users:(("cupsd",pid=500,fd=7))
LISTEN 0      128          0.0.0.0:22         0.0.0.0:*    users:(("sshd",pid=611,fd=3))
LISTEN 0      511                *:3000             *:*    users:(("node",pid=9921,fd=20))
LISTEN 0      50      [::ffff:127.0.0.1]:9000       *:*    users:(("java",pid=7000,fd=9))
LISTEN 0      50         0.0.0.0:8080       0.0.0.0:*    users:(("java",pid=12044,fd=30))
S
	;;
	"-tunpH state established") cat <<'S'
tcp   0      0      192.168.1.5:51234   140.82.112.25:443  users:(("firefox",pid=1234,fd=88))
tcp   0      0      192.168.1.5:51236   151.101.1.69:443   users:(("firefox",pid=1234,fd=90))
tcp   0      0      127.0.0.1:5432      127.0.0.1:40000    users:(("postgres",pid=4102,fd=5))
tcp   0      0      [::1]:8080          [::1]:51000        users:(("java",pid=12044,fd=31))
udp   0      0      192.168.1.5:41000   1.1.1.1:53         users:(("systemd-resolve",pid=300,fd=12))
S
	;;
	*) exit 1 ;;
esac
FAKE
stub ps 'printf "  500 root 3600 /usr/bin/cupsd -l\n  611 root 3600 /usr/bin/sshd -D\n 9921 dev 600 node vite\n 7000 dev 60 java -jar x\n12044 dev 60 java app\n"'
chmod +x "$tmp/bin"/*
run() { env BXOS_SYSTEMD_RUN_DIR="${SYSD_DIR:-$tmp/sysd}" HOME="$tmp/home" USER=dev PATH="$tmp/bin:${FWDIR-$tmp/fw}:$PATH" LOG="$LOG" FW_RUNNING="${FW_RUNNING:-1}" FW_DENY="${FW_DENY:-0}" BXOS_FIREWALLD_DIR="$tmp/etcfw" BXOS_FIREWALLD_LIB_DIR="$tmp/libfw" UFW="${UFW:-3}" NOCONN="${NOCONN:-0}" XDG_RUNTIME_DIR="$tmp/run" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
mutated() { grep -qE 'sudo |nmcli connection (modify|up)|pacman -S|bxos install' "$LOG"; }
events="$tmp/home/.local/state/bxos/security-events.jsonl"
cfg="$tmp/home/.config/bxos/security.json"

# ---- usage ----
[[ "$(code "$binary" security firewall nonsense)" == 2 ]] || fail 'firewall usage exits 2'
[[ "$(code "$binary" security profile nonsense x y z)" == 2 ]] || fail 'profile usage exits 2'
[[ "$(code "$binary" security exposure nonsense)" == 2 ]] || fail 'exposure usage exits 2'
[[ "$(code "$binary" security firewall allow 70000)" == 2 ]] || fail 'a port over 65535 exits 2'
[[ "$(code "$binary" security firewall allow 80/sctp)" == 2 ]] || fail 'only tcp and udp'
[[ "$(code "$binary" security firewall allow 8080 --for=soon)" == 2 ]] || fail 'a bad --for exits 2'

# ---- the existing parts still answer ----
run "$binary" security status --json | jq -e '.data | has("fingerprint") and has("ssh_server") and has("passwordless_sudo")' >/dev/null || fail 'security status is unchanged'

# ---- firewall status ----
run "$binary" security firewall status --json | jq -e '.data.installed and .data.running and .data.default_zone == "public" and (.data.ufw_active | not)
	and .data.active_zones[0].name == "home" and .data.active_zones[0].interfaces == ["wlan0"] and .data.active_zones[0].ports == ["8080/tcp"]
	and .data.active_zones[0].services == ["mdns","ssh"]' >/dev/null || fail "firewall status: $(run "$binary" security firewall status --json)"
FW_RUNNING=0 run "$binary" security firewall status --json | jq -e '.data.installed and (.data.running | not) and .data.active_zones == []' >/dev/null || fail 'status when stopped'
FWDIR="$tmp/none" run "$binary" security firewall status --json | jq -e '(.data.installed | not) and (.data.running | not)' >/dev/null || fail 'status when not installed'
run "$binary" security firewall --json | jq -e '.data.running' >/dev/null || fail 'firewall alone is status'
run "$binary" security firewall list --json | jq -e '.data.default_zone == "public" and (.data.zones | length) == 3 and (.data.zones[] | select(.name == "home") | .active)
	and (.data.zones[] | select(.name == "public") | .default) and (.data.zones[] | select(.name == "drop") | .target == "DROP")' >/dev/null || fail 'firewall list'
[[ "$(FW_RUNNING=0 code "$binary" security firewall list)" == 4 ]] || fail 'list when stopped exits 4'

# ---- on: install, ufw off, enable; plans change nothing ----
: > "$LOG"; [[ "$(FWDIR="$tmp/none" UFW=0 code "$binary" security firewall on)" == 2 ]] || fail 'on without --yes is a plan'
! mutated || fail "the plan ran something: $(cat "$LOG")"
FWDIR="$tmp/none" UFW=0 run "$binary" security firewall on --dry-run | grep -q 'bxos install firewalld --yes' || fail 'the dry run shows the install'
: > "$LOG"; FWDIR="$tmp/none" UFW=0 run "$binary" security firewall on --yes >/dev/null
has 'bxos install firewalld --yes' || fail "on installs firewalld: $(cat "$LOG")"
has 'sudo systemctl disable --now ufw.service' || fail 'on turns ufw off'
# in a chroot (no /run/systemd/system) is-active can exit 0 for anything: ufw is not taken for active there
: > "$LOG"; FWDIR="$tmp/none" UFW=0 SYSD_DIR="$tmp/no-systemd" run "$binary" security firewall on --yes >/dev/null
! has 'disable --now ufw.service' && has 'sudo systemctl enable --now firewalld.service' || fail 'in a chroot, on leaves ufw alone'
SYSD_DIR="$tmp/no-systemd" UFW=0 run "$binary" security firewall status --json | jq -e '.data.ufw_active | not' >/dev/null || fail 'in a chroot, status does not report ufw active'
has 'sudo systemctl enable --now firewalld.service' || fail 'on enables firewalld'
[[ "$(grep -n 'disable --now ufw.service' "$LOG" | head -n 1 | cut -d: -f1)" -lt "$(grep -n 'enable --now firewalld' "$LOG" | head -n 1 | cut -d: -f1)" ]] || fail 'ufw goes off before firewalld starts'
jq -e 'select(.kind == "firewall.on" and .source == "firewall")' "$events" >/dev/null || fail 'on is logged'
run "$binary" security firewall on --json | jq -e '.data.already' >/dev/null || fail 'on when running says already'
: > "$LOG"; FW_RUNNING=0 run "$binary" security firewall on --yes >/dev/null; has 'sudo systemctl enable --now firewalld.service' && ! has 'bxos install' || fail 'on when installed only enables'

# ---- off, and the policy lock ----
: > "$LOG"; [[ "$(code "$binary" security firewall off)" == 2 ]] && ! mutated || fail 'off without --yes is a plan'
run "$binary" security firewall off --yes >/dev/null; has 'sudo systemctl disable --now firewalld.service' || fail 'off disables firewalld'
mkdir -p "$(dirname "$cfg")"; echo '{"policy":{"name":"Acme dev","locked":["firewall"]}}' > "$cfg"
[[ "$(code "$binary" security firewall off --yes)" == 4 ]] || fail 'a locked firewall cannot be turned off'
{ run "$binary" security firewall off --yes 2>&1 || true; } | grep -q 'Acme dev' || fail 'the refusal names the policy'
rm -f "$cfg"

# ---- zone ----
run "$binary" security firewall zone --json | jq -e '.data.default_zone == "public" and .data.active_zones[0].name == "home"' >/dev/null || fail 'zone shows the zones'
[[ "$(code "$binary" security firewall zone nowhere --yes)" == 4 ]] || fail 'an unknown zone exits 4'
run "$binary" security firewall zone public --json | jq -e '.data.already' >/dev/null || fail 'the default zone again is already'
: > "$LOG"; [[ "$(code "$binary" security firewall zone home)" == 2 ]] && ! mutated || fail 'zone without --yes is a plan'
run "$binary" security firewall zone home --yes >/dev/null; has 'sudo firewall-cmd --set-default-zone=home' || fail 'zone sets the default'

# ---- allow and close ----
: > "$LOG"; [[ "$(code "$binary" security firewall allow 8443)" == 2 ]] && ! mutated || fail 'allow without --yes is a plan'
{ run "$binary" security firewall allow 8443 --json || true; } | jq -e '.exit == 2 and .data.zone == "home" and .data.permanent and (.data.commands | length) == 2' >/dev/null || fail 'allow plan JSON'
: > "$LOG"; run "$binary" security firewall allow 8443 --yes >/dev/null
has 'sudo firewall-cmd --zone=home --add-port=8443/tcp' && has 'sudo firewall-cmd --permanent --zone=home --add-port=8443/tcp' || fail "allow without --for is runtime and permanent: $(cat "$LOG")"
: > "$LOG"; run "$binary" security firewall allow 5353/udp --zone=public --for=1h --yes >/dev/null
has 'sudo firewall-cmd --zone=public --add-port=5353/udp --timeout=1h' || fail "allow --for is a timed rule: $(cat "$LOG")"
! has '--permanent' || fail 'a timed rule is not permanent'
: > "$LOG"; run "$binary" security firewall allow 9000 --for=2d --yes >/dev/null; has '--add-port=9000/tcp --timeout=48h' || fail '2d becomes 48h'
[[ "$(code "$binary" security firewall allow 8443 --zone=nowhere --yes)" == 4 ]] || fail 'allow in an unknown zone exits 4'
[[ "$(FW_RUNNING=0 code "$binary" security firewall allow 8443 --yes)" == 4 ]] || fail 'allow when the firewall is off exits 4'
: > "$LOG"; run "$binary" security firewall close 8443 --yes >/dev/null
has 'sudo firewall-cmd --zone=home --remove-port=8443/tcp' && has 'sudo firewall-cmd --permanent --zone=home --remove-port=8443/tcp' || fail 'close removes both'
jq -e 'select(.kind == "port.open" and .data.port == 5353 and .data.timeout == "1h")' "$events" >/dev/null || fail 'allow is logged'
jq -e 'select(.kind == "port.close" and .data.port == 8443)' "$events" >/dev/null || fail 'close is logged'

# ---- profiles ----
run "$binary" security profile --json | jq -e '[.data.profiles[].name] == ["home","office","travel","lockdown"] and .data.default == "travel" and .data.active == ""
	and (.data.profiles[] | select(.name == "lockdown") | .zone == "drop" and .mac == "random" and .guard == "block" and (.sharing | not))
	and (.data.profiles[] | select(.name == "home") | .zone == "home" and .mac == "stable" and .sharing)
	and (.data.profiles[] | select(.name == "office") | .zone == "work")' >/dev/null || fail "profile list: $(run "$binary" security profile --json)"
[[ "$(code "$binary" security profile use nowhere --yes)" == 4 ]] || fail 'an unknown profile exits 4'
[[ "$(NOCONN=1 code "$binary" security profile use home --yes)" == 4 ]] || fail 'use without a connection exits 4'
: > "$LOG"; [[ "$(code "$binary" security profile use travel)" == 2 ]] && ! mutated || fail 'use without --yes is a plan'
[[ ! -e "$cfg" ]] || fail 'the plan wrote security.json'
: > "$LOG"; run "$binary" security profile use travel --yes >/dev/null
has 'nmcli connection modify HomeNet connection.zone public 802-11-wireless.cloned-mac-address random' && has 'nmcli connection up HomeNet' || fail "use applies zone and MAC: $(cat "$LOG")"
jq -e '.active_profile == "travel"' "$cfg" >/dev/null || fail 'use records the active profile'
jq -e 'select(.kind == "profile.use" and .data.profile == "travel")' "$events" >/dev/null || fail 'use is logged'
[[ "$(code "$binary" security profile map NoSuchNet home --yes)" == 4 ]] || fail 'map of an unsaved network exits 4'
: > "$LOG"; [[ "$(code "$binary" security profile map CafeSSID travel)" == 2 ]] && ! mutated || fail 'map without --yes is a plan'
: > "$LOG"; run "$binary" security profile map CafeSSID lockdown --yes >/dev/null
has 'nmcli connection modify Cafe Wifi connection.zone drop 802-11-wireless.cloned-mac-address random' || fail "map finds the connection by SSID: $(cat "$LOG")"
run "$binary" security profile map HomeNet home --yes >/dev/null
run "$binary" security profile list --json | jq -e '.data.active == "travel" and (.data.profiles[] | select(.name == "lockdown") | .ssids == ["CafeSSID"])
	and (.data.profiles[] | select(.name == "travel") | .active) and .data.wifi.HomeNet == "home"' >/dev/null || fail 'list shows the mappings'
: > "$LOG"; run "$binary" security profile unmap CafeSSID --yes >/dev/null
has 'nmcli connection modify Cafe Wifi connection.zone  802-11-wireless.cloned-mac-address ' || fail "unmap resets the connection: $(cat "$LOG")"
jq -e '.wifi | has("CafeSSID") | not' "$cfg" >/dev/null || fail 'unmap removes the mapping'
run "$binary" security profile unmap CafeSSID --json | jq -e '.data.already' >/dev/null || fail 'unmap twice is already'
: > "$LOG"; run "$binary" security profile default office --yes >/dev/null
has 'sudo firewall-cmd --set-default-zone=work' || fail 'default sets the zone'
jq -e '.default_profile == "office"' "$cfg" >/dev/null || fail 'default is recorded'
# an override in security.json (a VPN name, another MAC) is used
jq '.profiles = {"home": {"mac": "random"}, "cafe": {"zone": "public"}}' "$cfg" > "$cfg.new" && mv "$cfg.new" "$cfg"
run "$binary" security profile --json | jq -e '(.data.profiles[] | select(.name == "home") | .mac == "random" and .builtin) and (.data.profiles[] | select(.name == "cafe") | .builtin | not)' >/dev/null || fail 'overrides and own profiles'

# ---- exposure ----
run "$binary" security exposure --json | jq -e '.data.firewall.running and .data.firewall.zone == "home"
	and (.data.ports[] | select(.port == 631) | .reachable == "local")
	and (.data.ports[] | select(.port == 9000) | .reachable == "local")
	and (.data.ports[] | select(.port == 22) | .reachable == "network")
	and (.data.ports[] | select(.port == 8080) | .reachable == "network")
	and (.data.ports[] | select(.port == 3000) | .reachable == "blocked" and .process == "node" and .address == "*")' >/dev/null || fail "exposure: $(run "$binary" security exposure --json)"
FW_RUNNING=0 run "$binary" security exposure --json | jq -e '(.data.firewall.running | not) and (.data.ports[] | select(.port == 3000) | .reachable == "network") and (.data.ports[] | select(.port == 631) | .reachable == "local")' >/dev/null || fail 'exposure with the firewall off'
: > "$LOG"; [[ "$(code "$binary" security exposure share 3000)" == 2 ]] && ! mutated || fail 'share without --yes is a plan'
: > "$LOG"; run "$binary" security exposure share 3000 --yes >/dev/null; has 'sudo firewall-cmd --zone=home --add-port=3000/tcp --timeout=1h' && ! has '--permanent' || fail "share is a one hour rule: $(cat "$LOG")"
: > "$LOG"; run "$binary" security exposure share 3000 --for=15m --yes >/dev/null; has '--timeout=15m' || fail 'share --for'
: > "$LOG"; run "$binary" security exposure private 8080 --yes >/dev/null; has 'sudo firewall-cmd --zone=home --remove-port=8080/tcp' || fail 'private closes the port'
jq -e 'select(.source == "exposure" and .kind == "port.open")' "$events" >/dev/null || fail 'share is logged as exposure'
run "$binary" ports list --json | jq -e '.data.ports[] | select(.port == 22) | .address == "0.0.0.0"' >/dev/null || fail 'ports list carries the address'

# ---- traffic ----
run "$binary" security traffic --json | jq -e '.data.total == 3 and (.data.connections | map(.app) | index("postgres") | not) and (.data.connections | map(.app) | index("java") | not)
	and .data.apps[0].app == "firefox" and .data.apps[0].count == 2 and .data.apps[0].pids == [1234]
	and (.data.connections[] | select(.app == "systemd-resolve") | .proto == "udp" and .remote == "1.1.1.1" and .port == 53)
	and (.data.connections[0] | .remote == "140.82.112.25" and .port == 443 and .pid == 1234)' >/dev/null || fail "traffic: $(run "$binary" security traffic --json)"

# ---- the events file keeps the newest 5000 lines ----
{ for i in $(seq 1 5000); do echo '{"at":"2026-01-01T00:00:00","source":"test","kind":"old","text":"old","data":{}}'; done; } > "$events"
run "$binary" security firewall close 8443 --yes >/dev/null
[[ "$(wc -l < "$events")" == 5000 ]] || fail "the events file is capped: $(wc -l < "$events")"
[[ "$(tail -n 1 "$events" | jq -r .kind)" == port.close ]] || fail 'the newest event is kept'

# ---- firewalld will not answer a normal user: status reads its files (DefaultZone, saved zones, shipped zones) ----
mkdir -p "$tmp/etcfw/zones" "$tmp/libfw/zones"
printf '# comment\nDefaultZone=home\n' > "$tmp/etcfw/firewalld.conf"
cat > "$tmp/etcfw/zones/home.xml" <<'X'
<?xml version="1.0" encoding="utf-8"?>
<zone target="default">
  <short>Home</short>
  <service name="ssh"/>
  <service name="mdns"/>
  <port protocol="tcp" port="8080"/>
  <port port="5353" protocol="udp"/>
</zone>
X
cat > "$tmp/libfw/zones/work.xml" <<'X'
<?xml version="1.0" encoding="utf-8"?>
<zone>
  <interface name="eth0"/>
  <service name="ssh"/>
</zone>
X
cp "$tmp/libfw/zones/work.xml" "$tmp/etcfw/zones/work.xml"
out=$(FW_DENY=1 run "$binary" security firewall status --json)
jq -e '.data.running and .data.read_from == "files" and .data.default_zone == "home"
	and (.data.active_zones[] | select(.name == "home") | (.ports == ["8080/tcp","5353/udp"]) and (.services == ["ssh","mdns"]))
	and (.data.active_zones[] | select(.name == "work") | .interfaces == ["eth0"])' <<<"$out" >/dev/null || fail "status from files: $out"
: > "$LOG"; FW_DENY=1 run "$binary" security firewall status --json >/dev/null
[[ "$(grep -c '^firewall-cmd' "$LOG")" -le 2 ]] || fail "one refused read, then files only: $(cat "$LOG")"
run "$binary" security firewall status --json | jq -e '.data.read_from == "firewalld"' >/dev/null || fail 'firewalld answering is read_from firewalld'

# ---- zone NAME while firewalld is stopped: firewall-offline-cmd writes it for when it starts ----
printf '#!/usr/bin/env bash\necho "firewall-offline-cmd $*" >> "$LOG"\n' > "$tmp/fw/firewall-offline-cmd"; chmod +x "$tmp/fw/firewall-offline-cmd"
: > "$LOG"; FW_RUNNING=0 run "$binary" security firewall zone work --yes >/dev/null; has 'sudo firewall-offline-cmd --set-default-zone=work' || fail "zone when stopped goes offline: $(cat "$LOG")"
[[ "$(FW_RUNNING=0 code "$binary" security firewall zone home --yes)" == 0 ]] || fail 'the default zone from the files is already set'
[[ "$(FW_RUNNING=0 code "$binary" security firewall zone nosuch --yes)" == 4 ]] || fail 'an unknown zone offline exits 4'
rm "$tmp/fw/firewall-offline-cmd"

# ---- the events file is JSON lines with the contract's keys ----
jq -e 'has("at") and has("source") and has("kind") and has("text") and has("data")' "$events" >/dev/null || fail 'event shape'
echo "security-firewall-test: ok"
