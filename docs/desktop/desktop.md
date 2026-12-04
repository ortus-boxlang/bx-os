---
title: The desktop
order: 1
summary: The BxRig shell, its bar and panels, and the everyday tools around them.
---

# The desktop

BxRig is its own desktop shell: tiling or floating windows, a bar with panels, a dock, a launcher and Mac-style keys, with its own login session called **BxRig**. It is built on Hyprland and Noctalia.

## Try it

```bash
bxrig session set bxrig         # what the login screen starts
bxrig menu                      # the control center menu (Super+Alt+Space)
bxrig screenshot region         # Print
```

![The notification center: every notification, by day](../assets/screenshots/notification-center.webp)

```mermaid
flowchart LR
  A["Login screen"] --> B["BxRig session"]
  B --> D["bxrig.lua: shortcuts, generated"]
  B --> E["hyprland.lua: yours"]
```

## The BxRig session

`bxrig setup hyprland` adds a login session called **BxRig** (`/usr/share/wayland-sessions/bxrig.desktop`). Pick it at the login screen, or run `bxrig session set bxrig` to have the login screen preselect it.

## The shell

`bxrig setup hyprland` installs the packages one by one and writes the starter configuration once. `~/.config/hypr/hyprland.lua` is yours. BxRig owns `~/.config/hypr/bxrig.lua`, which it regenerates from the [shortcut table](shortcuts.md); never edit that file by hand. See [Your own config](../customize/your-own-config.md).

### Tiling or floating windows

The welcome wizard offers both window styles. Choose **Floating windows** there, or run `bxrig appearance layout floating`, for overlapping windows that you move and resize yourself. Floating is a persistent default, not a one-time toggle: new windows float on every workspace and after you log in again. **Super+T** (**Super+Alt+T** with Mac-style keys) tiles or floats one window, and `bxrig appearance layout dwindle` brings back automatic tiling as the default. The same choices are in the menu under **Appearance > Windows > Layout**.

### The bar's panels

The Noctalia bar carries three BxRig panels and the notifications. Each opens from its button on the bar or a key.

| | |
| --- | --- |
| ![The world clock: every time zone, how far it is from you, and day or night](../assets/screenshots/panel-world-clock.webp)<br>**World clock** · the globe before the time, or <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>W</kbd>. The zones are yours: `bxrig time world add Asia/Tokyo --yes` | ![The coding agents panel](../assets/screenshots/panel-agents.webp)<br>**Coding agents** · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>A</kbd>. The agents you have installed, their accounts and limits; launch one with a click. **Edit agents** (or `bxrig ai panel add\|remove ID --yes`) chooses which show |
| ![The theme switcher](../assets/screenshots/panel-theme-switcher.webp)<br>**Theme switcher** · <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd>. See [Themes](../customize/themes.md) | ![Stacked notifications](../assets/screenshots/notifications.webp)<br>**Notifications** stack in the top corner, rounded and in the theme's colors. <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>,</kbd> acts on the newest, <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>,</kbd> opens them all |


### Detach a panel into a window

Every bar panel (system, quick settings, themes, clock, power, VPN, developer, agents) has a **Detach** button in its header. It closes the popup and opens the same panel as a window a little bigger than the popup, centered on the screen. The window stays open when you click elsewhere, so you can keep it beside your work. **Dock** in the window's header closes it and brings the popup back.

Panels that have a terminal version also get a terminal button: the system panel opens the Control Center dashboard, the agents panel its Agents page, and the theme switcher its Themes page, each with `bxrig tui PAGE` in your terminal. A terminal is a normal window, so that one you can resize and tile.

The window is a second entry of the same plugin (`panel-window`, `themes-window`), so it also opens from a key or a script: `noctalia msg panel-toggle bxrig/clock:panel-window`. Noctalia fixes a panel's size in its manifest, so the window has one size and cannot be dragged to resize.

![The system panel as a window](../assets/screenshots/panel-window-system.webp)

![The agents panel as a window, with the terminal button](../assets/screenshots/panel-window-agents.webp)

![The theme switcher as a window](../assets/screenshots/panel-window-themes.webp)

## Everyday tools

The shortcuts below are the Traditional style unless noted. Every key is a row of the [shortcut table](shortcuts.md), in the style you chose.

| Do | Command | Shortcut |
|---|---|---|
| Control center | `bxrig menu` | `Super+Alt+Space` |
| Launcher (apps, actions, themes, answers) | `bxrig runner launch` (the launcher you chose); `bxrig launcher search QUERY` is the same list as data; `bxrig apps` is the All apps window | `Super+Space` |
| Hardware menu | `bxrig menu open hardware` | `Super+Ctrl+H` |
| Screenshot | `bxrig screenshot screen\|region\|window`, [settings](capture.md) | `Print` (region); Mac style also `Super+Shift+3` / `4` / `5` (the `5` Capture panel) |
| Text from the screen | `bxrig screenshot ocr` | in the Capture menu |
| QR codes | `bxrig screenshot qr`, `bxrig qr TEXT` | |
| Color picker | `bxrig screenshot color` | `Super+Print` |
| Record the screen | `bxrig record toggle [--region] [--audio=desktop\|mic]` | `Super+Shift+R` (`Super+Alt+Shift+R` a region, `Alt+Print` with desktop audio) |
| Webcam preview | `bxrig webcam toggle` | `Super+Ctrl+Alt+V` |
| Clipboard history | `bxrig clipboard pick` | `Super+Ctrl+V` |
| Dictation | `bxrig dictation toggle` | `Alt+Space` |
| Do Not Disturb | `bxrig notify dnd toggle`, `notify snooze 30m` | `Super+Ctrl+Alt+Comma` |
| Time, battery, weather | `bxrig notify time\|battery\|weather` | `Super+Ctrl+Alt+T` / `B` / `W` |
| Night shift | `bxrig nightshift on\|off\|toggle` | menu only |
| Hide or show the bar; autohide or show the dock | `bxrig appearance bar toggle`, `appearance dock toggle` | `Super+Ctrl+Alt+F`, `Super+Alt+D` |
| Emoji | `bxrig emoji` | `Super+Ctrl+E` |
| Media player (mini, volume, mute) | `bxrig media`; the panel is `noctalia msg panel-toggle bxrig/media:mini` | `Super+Ctrl+M` |
| VPN panel (Tailscale, NordVPN, Mullvad, profiles) | `bxrig vpn`; the panel is `noctalia msg panel-toggle bxrig/vpn:panel` | the shield on the bar |
| Displays and Cast (layouts, scale, brightness, TV) | `bxrig display`, `bxrig cast`; the panel is `noctalia msg panel-toggle bxrig/display:panel` | `Super+Ctrl+D`, the Display tile in Quick settings |
| Clock, weather and time zones | `bxrig weather`, `bxrig time`; the panel is `noctalia msg panel-toggle bxrig/clock:panel` | click the clock, `Super+Alt+W` |
| Ports and Force Quit | `bxrig ports`, `bxrig forcequit`; the panel is `noctalia msg panel-toggle bxrig/forcequit:panel` | Developer panel Ports tab, `Super+Alt+Escape` |
| Quick settings tiles (choose, order, your own) | `bxrig quick`; the panel is `noctalia msg panel-toggle bxrig/quick:panel` | the sliders icon on the bar |
| Force quit | `bxrig forcequit` | `Super+Alt+Escape` |
| Overview | `bxrig overview` | `Super+Ctrl+Up` |
| Minimize / restore | `bxrig window minimize\|restore` | `Super+H` / `Super+Shift+H` |
| Maximize | (key binding) | `Super+M` |
| Snap to a half | `bxrig window snap left\|right\|top\|bottom` | `Super+Alt+` arrows |
| Center a floating window | (key binding) | `Super+Alt+Shift+C` |
| Last workspace | (key binding) | `Super+Ctrl+Tab` |
| Window / workspace to another monitor | (key binding) | `Super+Ctrl+Shift+` / `Super+Alt+Shift+` arrows |
| Next layout on this workspace | (key binding) | `Super+Shift+J` |
| Narrower / wider column | (key binding) | `Super+Minus` / `Super+Equal` |
| Quake console | `bxrig window quake`, `window quake send` | `Super+Shift+Grave` / `Super+Ctrl+Grave` |
| Private browser window | `bxrig browser private [URL]` | `Super+Alt+Shift+B` (Mac style `Super+Shift+N`) |
| File manager in this folder | `bxrig files here [DIR]` | `Super+Alt+Shift+F` |
| Lock | `bxrig system lock` | `Super+Ctrl+L` |
| Pull-down AI shell | `bxrig ai shell` | ``Super+` `` |


The quake console is the special workspace `qconsole`: the first press starts your default terminal on it. The private window uses the default browser (`bxrig default browser`). The webcam preview needs `mpv`, and recording with audio needs `pactl`.

Night shift runs `wlsunset` with your time zone's sunrise and sunset (no network lookup).


## Trackpads and Apple devices

`bxrig input gestures --yes` sets up three-finger swipes (workspaces, overview) with `libinput-gestures`. `bxrig input doctor` checks Magic Mouse and Magic Trackpad support (the kernel driver, loaded or built in, Bluetooth, the `input` group). `bxrig input status` finds Apple Magic and Logitech devices and `bxrig input offer` installs the helpers for them (Solaar for Logitech, libratbag and Piper for gaming mice, upower): see [Mice, trackpads and keyboards](input.md). For Option-key characters like a Mac, pick the **English (US, Macintosh)** keyboard layout in the wizard. `bxrig airplay on` starts an AirPlay receiver.

## Hot corners

Rest the pointer in a screen corner to run an action. The defaults are Mac-like: top left the overview, top right the notifications, bottom left the desktop, bottom right the lock screen. Change any corner (they are Noctalia's hot corners):

```bash
bxrig hotcorners                                      # what each corner does
bxrig hotcorners set top-left=launcher bottom-right=lock --yes
bxrig hotcorners off --yes
```

Actions: `none`, `overview`, `notifications`, `desktop`, `lock`, `launcher`, `agents`, `themes`.

## Screensaver

After 2.5 minutes idle, BXRIG art in your theme's colours fills every monitor; after 5 minutes the screen locks. Any key or mouse move closes it. Six effects take turns, a minute each: a gradient sweeping across BXRIG, the BxRig laptop with a glint, BoxLang code rain, a drifting clock, a starfield and your own logo.

```bash
bxrig screensaver preview              # try it in this terminal (preview clock for one effect)
bxrig screensaver                      # the settings and the effects
bxrig screensaver set screensaver=300 lock=600 --yes
bxrig screensaver set effects=clock,stars --yes
bxrig screensaver logo text ACME --yes # or: logo image ~/Pictures/logo.png, logo reset
bxrig screensaver off --yes            # no screensaver; the lock stays
```

Noctalia runs it as an idle behavior, and a video or **Stay awake** holds it off. It is also in the menu (*System > Screensaver*) and on the Control Center's Look page.

## Boot splash

`bxrig setup boot --yes` puts the BxRig splash on the boot screen (Plymouth): the laptop fades in over a soft glow while the dots pulse, and an encrypted disk asks for its password on the same screen. It shows the plan first, keeps a backup of `/etc/mkinitcpio.conf`, and adds `quiet splash` to the kernel command line of Limine, GRUB or systemd-boot (a copy of each file it edits is kept as `FILE.bxrig-backup`; a loader it does not know is left alone and the plan says where to add the words). `bxrig setup undo boot --yes` puts the previous theme and those files back. The installer runs this for you.

<video src="../assets/clips/boot-splash.webm" poster="../assets/screenshots/boot-splash.webp" autoplay loop muted playsinline width="100%"></video>

### The disk unlock screen

On an encrypted disk the password prompt gets its own screen: the BxRig logo top left, a locked disk, "Unlock your disk" and a rounded field with one dot per character. A wrong password turns the disk and the field red, shakes them and says so; the right one opens the padlock and the splash takes over. `bxrig login status` tells you whether your root disk is encrypted, and `bxrig setup boot` says in its plan whether you will see this screen. On a disk that is not encrypted there is no prompt, so there is nothing to show.

![Waiting for the password](../assets/screenshots/boot-unlock.webp)

![A wrong password](../assets/screenshots/boot-unlock-wrong.webp)

![The padlock opens](../assets/screenshots/boot-unlock-open.webp)

Plymouth's script plugin has no clock, battery or keyboard-layout information, so this screen has none of them (the login screen shows the layout). It also has no callback for a refused password: the screen treats a prompt that comes back with an emptied field straight after a longer entry as one. The images above are drawn from the same image files at the same positions as the real screen.


Look and hardware have their own pages: [Appearance](../customize/appearance.md) for the bar, dock, windows and fonts, and [Displays, power and time](system.md) for monitors, laptop power and the time zone. The [menu](menu.md) has all of it as one menu.

Next: [The menu](menu.md), [Shortcuts](shortcuts.md), [Appearance](../customize/appearance.md).

## Login screen

`bxrig login enable --yes` puts the BxRig login screen on SDDM (the installer runs it for you). Your photo and name, a password field, the BxRig logo top left, the clock, the keyboard layout, a session selector (BxRig is preselected and the last one you used is remembered) and Power. A wrong password shakes the field, like a Mac, and the screen says how many tries are left. After too many it says the account is locked and for how long. Those numbers come from your system's PAM `faillock` settings (`/etc/security/faillock.conf`; 3 tries and 10 minutes when it sets nothing), never from a guess.

![The BxRig login screen](../assets/screenshots/login-screen.webp)

![After too many wrong passwords](../assets/screenshots/login-screen-locked.webp)

The login screen follows your theme. `bxrig theme set` (and the theme switcher) copies the theme's colors, its wallpaper and the lockout rule into the login theme, so a light theme gives a light login screen with the dark "Rig" logo.

![A light theme](../assets/screenshots/login-screen-light.webp)

| Command | What it does |
|---|---|
| `bxrig login status` | SDDM, the sessions, the lockout rule and whether the root disk is encrypted |
| `bxrig login enable --yes` | Installs the theme, makes it SDDM's theme, installs the sync helper and its sudoers rule, preselects the BxRig session |
| `bxrig login sync` | Copies the active theme to the login screen (`theme set` runs it) |
| `bxrig login disable --yes` | Removes it all; SDDM goes back to its own theme |
| `bxrig login autologin on --yes` | Encrypted disks only: skip the SDDM password, because you just typed the disk password at boot |
| `bxrig login autologin off --yes` | Brings the SDDM password prompt back |

`enable` shows the plan first. Updating the login screen needs root, so it installs one small helper owned by root and a sudoers rule that lets your user run only that helper without a password. The helper checks every value it is given, reads no file of yours (the wallpaper comes in on its input) and writes only inside the theme folder. The login screen counts wrong tries itself, so the count starts again if SDDM restarts. It cannot show Wi-Fi or battery, because SDDM has no access to them.

### Automatic login on an encrypted disk

If your root disk is encrypted you already type a password at boot, and the login screen asks for another one right after it. `bxrig login autologin on --yes` removes the second one: it writes `/etc/sddm.conf.d/20-bxrig-autologin.conf` (your user, the BxRig session) and nothing else. It is refused on a disk that is not encrypted, because then the login password is the only lock. The plan says what changes: your keyring (GNOME Keyring or KWallet) is normally unlocked by your login password, so it will not unlock by itself and apps that need it ask for its password the first time. The lock screen stays on: the idle lock, the lock key and the hot corner still ask for your password. `bxrig login autologin off --yes` puts the prompt back, and `bxrig login status` shows which way it is.
