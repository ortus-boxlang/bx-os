#!/bin/bash
# start sway headless and the real Noctalia with the generated plugin
pkill -x noctalia; pkill -x sway; sleep .5
export XDG_RUNTIME_DIR=/run/user/0 WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 LIBGL_ALWAYS_SOFTWARE=1 HOME=/root XDG_CURRENT_DESKTOP=sway
unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy
mkdir -p $XDG_RUNTIME_DIR ~/.config/noctalia ~/.local/share/noctalia/plugins; chmod 700 $XDG_RUNTIME_DIR
rm -rf ~/.local/share/noctalia/plugins/weather; cp -r /spike/adapter/acme-weather ~/.local/share/noctalia/plugins/weather
cat > ~/.config/noctalia/config.toml <<'C'
[plugins]
enabled = ["bxos-plugin/weather"]
auto_update = "none"
[widget.weather-plugin]
type = "bxos-plugin/weather:bar"
[bar.main]
start = ["workspaces"]
center = ["clock"]
end = ["weather-plugin", "volume"]
C
dbus-run-session -- bash -c 'sway -c /spike/sway.conf > /spike/sway.log 2>&1 & sleep 1.5; export WAYLAND_DISPLAY=$(ls $XDG_RUNTIME_DIR | grep -E "^wayland-[0-9]+$" | head -1); export SWAYSOCK=$(ls $XDG_RUNTIME_DIR/sway-ipc.*.sock | head -1); echo "export XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR WAYLAND_DISPLAY=$WAYLAND_DISPLAY SWAYSOCK=$SWAYSOCK DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" > /spike/env; export BXOS_SEND=$(cat /spike/run/send); noctalia > /spike/noctalia.log 2>&1'
