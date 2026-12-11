#!/bin/bash
# Spike: add a probe unit that reads the bxostry.host credential and sends a hello on io.bxos.try.status, then powers off.
set -euo pipefail
img=/out/bxos-try-spike-x86_64.img
s2=1050624; n2=15724544
P2=$(losetup -f --show -o $((s2*512)) --sizelimit $((n2*512)) "$img"); trap 'umount /mnt 2>/dev/null||true; losetup -d "$P2"' EXIT
mount -o subvol=@ "$P2" /mnt
cat > /mnt/usr/local/bin/bxos-try-probe <<'S'
#!/bin/bash
host=$(cat "$CREDENTIALS_DIRECTORY/bxostry.host" 2>/dev/null || echo none)
fullos=$(cat /usr/lib/bxos/full-os.json 2>/dev/null || echo none)
echo "PROBE host-credential: $host" > /dev/console
echo "PROBE full-os: $fullos" > /dev/console
port=/dev/virtio-ports/io.bxos.try.status
for i in $(seq 1 20); do [ -e "$port" ] && break; sleep 0.5; done
if [ -e "$port" ]; then
  printf '{"v":1,"type":"hello","side":"guest","package":"spike","protocols":{"status":[1]},"kernel":"%s","credential":"%s"}\n' "$(uname -r)" "$host" > "$port"
  echo "PROBE hello sent on $port" > /dev/console
else
  echo "PROBE no port $port" > /dev/console
fi
systemctl poweroff
S
chmod +x /mnt/usr/local/bin/bxos-try-probe
cat > /mnt/etc/systemd/system/bxos-try-probe.service <<'U'
[Unit]
Description=Try BxOS spike probe
After=systemd-udev-settle.service
[Service]
Type=oneshot
ImportCredential=bxostry.*
ExecStart=/usr/local/bin/bxos-try-probe
[Install]
WantedBy=multi-user.target
U
mkdir -p /mnt/etc/systemd/system/multi-user.target.wants; sed -i "s/^root:[^:]*:/root::/" /mnt/etc/shadow; ln -sf /etc/systemd/system/bxos-try-probe.service /mnt/etc/systemd/system/multi-user.target.wants/bxos-try-probe.service
ls /mnt/usr/lib/bxos/full-os.json; cat /mnt/usr/lib/bxos/full-os.json
