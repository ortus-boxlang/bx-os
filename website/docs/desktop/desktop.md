---
title: The desktop
order: 1
summary: The BxOS shell, its bar and panels, and the everyday tools around them.
---

# The desktop

BxOS is its own desktop shell: tiling or floating windows, a bar with panels, a dock, a launcher and Mac-style keys, with its own login session called **BxOS**. It is built on Hyprland and Noctalia.

## Try it

```bash
bxos session set bxos         # what the login screen starts
bxos menu                      # the control center menu (Super+Alt+Space)
bxos screenshot region         # Print
```

![The notification center: every notification, by day](../../assets/screenshots/notification-center.webp)

```mermaid
flowchart LR
  A["Login screen"] --> B["BxOS session"]
  B --> D["bxos.lua: shortcuts, generated"]
  B --> E["hyprland.lua: yours"]
```

## The BxOS session

`bxos setup hyprland` adds a login session called **BxOS** (`/usr/share/wayland-sessions/bxos.desktop`). Pick it at the login screen, or run `bxos session set bxos` to have the login screen preselect it.

## The shell

`bxos setup hyprland` installs the packages one by one and writes the starter configuration once. `~/.config/hypr/hyprland.lua` is yours. BxOS owns `~/.config/hypr/bxos.lua`, which it regenerates from the [shortcut table](shortcuts.md); never edit that file by hand. See [Your own config](../customize/your-own-config.md).

### Tiling or floating windows

The welcome wizard offers both window styles. Choose **Floating, Mac style** or **Floating, Windows style** there (Mac puts the dots on the left, Windows the buttons on the right), or run `bxos appearance layout floating`, for overlapping windows that you move and resize yourself. Floating is a persistent default, not a one-time toggle: new windows float on every workspace and after you log in again. **Super+T** (**Super+Alt+T** with Mac-style keys) tiles or floats one window, and `bxos appearance layout dwindle` brings back automatic tiling as the default. The same choices are in the menu under **Appearance > Windows > Layout**.

### The bar's panels

The Noctalia bar carries three BxOS panels and the notifications. Each opens from its button on the bar or a key.

| | |
| --- | --- |
| ![The world clock: every time zone, how far it is from you, and day or night](../../assets/screenshots/panel-world-clock.webp)<br>**World clock** · the globe before the time, or <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>W</kbd>. The zones are yours: `bxos time world add Asia/Tokyo --yes` | ![The coding agents panel](../../assets/screenshots/panel-agents.webp)<br>**Coding agents** · <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>A</kbd>. The agents you have installed, their accounts and limits; launch one with a click. **Edit agents** (or `bxos ai panel add\|remove ID --yes`) chooses which show |
| ![The theme switcher](../../assets/screenshots/panel-theme-switcher.webp)<br>**Theme switcher** · <kbd>Super</kbd>+<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Space</kbd>. See [Themes](../customize/themes.md) | ![Stacked notifications](../../assets/screenshots/notifications.webp)<br>**Notifications** stack in the top corner, rounded and in the theme's colors. <kbd>Super</kbd>+<kbd>Alt</kbd>+<kbd>,</kbd> acts on the newest, <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>,</kbd> opens them all |


### Detach a panel into a window

Every bar panel (system, quick settings, themes, clock, power, Security center, developer, agents) has a **Detach** button in its header. It closes the popup and opens the same panel as a window a little bigger than the popup, centered on the screen. The window stays open when you click elsewhere, so you can keep it beside your work. **Dock** in the window's header closes it and brings the popup back.

Panels that have a terminal version also get a terminal button: the system panel opens the Control Center dashboard, the agents panel its Agents page, and the theme switcher its Themes page, each with `bxos tui PAGE` in your terminal. A terminal is a normal window, so that one you can resize and tile.

The window is a second entry of the same plugin (`panel-window`, `themes-window`), so it also opens from a key or a script: `noctalia msg panel-toggle bxos/connect:datetime-window`. Noctalia fixes a panel's size in its manifest, so the window has one size and cannot be dragged to resize.

![The system panel as a window](../../assets/screenshots/panel-window-system.webp)

![The agents panel as a window, with the terminal button](../../assets/screenshots/panel-window-agents.webp)

![The theme switcher as a window](../../assets/screenshots/panel-window-themes.webp)

## Everyday tools

The shortcuts below are the Traditional style unless noted. Every key is a row of the [shortcut table](shortcuts.md), in the style you chose.

| Do | Command | Shortcut |
|---|---|---|
| Control center | `bxos menu` | `Super+Alt+Space` |
| Launcher (apps, actions, themes, answers) | `bxos runner launch` (the launcher you chose); `bxos launcher search QUERY` is the same list as data; `bxos apps` is the All apps window | `Super+Space` |
| Hardware menu | `bxos menu open hardware` | `Super+Ctrl+H` |
| Screenshot | `bxos screenshot screen\|region\|window`, [settings](capture.md) | `Print` (region); Mac style also `Super+Shift+3` / `4` / `5` (the `5` Capture panel) |
| Text from the screen | `bxos screenshot ocr` | in the Capture menu |
| QR codes | `bxos screenshot qr`, `bxos qr TEXT` | |
| Color picker | `bxos screenshot color` | `Super+Print` |
| Record the screen | `bxos record toggle [--region] [--audio=desktop\|mic]` | `Super+Shift+R` (`Super+Alt+Shift+R` a region, `Alt+Print` with desktop audio) |
| Webcam preview | `bxos webcam toggle` | `Super+Ctrl+Alt+V` |
| Clipboard history | `bxos clipboard pick` | `Super+Ctrl+V` |
| Dictation | `bxos dictation toggle` | `Alt+Space` |
| Do Not Disturb | `bxos notify dnd toggle`, `notify snooze 30m` | `Super+Ctrl+Alt+Comma` |
| Time, battery, weather | `bxos notify time\|battery\|weather` | `Super+Ctrl+Alt+T` / `B` / `W` |
| Night light (night shift) | `bxos nightshift on\|off\|toggle`, `nightshift schedule`, `nightshift temp` | the Night light tile in Quick settings, the Night light tab of the Display panel (click the display icon on the bar) |
| Hide or show the bar; autohide or show the dock | `bxos appearance bar toggle`, `appearance dock toggle` | `Super+Ctrl+Alt+F`, `Super+Alt+D` |
| Emoji | `bxos emoji` | `Super+Ctrl+E` |
| Media player (mini, volume, mute) | `bxos media`; the panel is `noctalia msg panel-toggle bxos/media:mini` | `Super+Ctrl+M` |
| Security center (firewall, profiles, scans, VPN, sign-in, privacy, team policy) | `bxos security`, `bxos vpn`; the panel is `noctalia msg panel-toggle bxos/security:panel [PAGE]` | the shield on the bar |
| Displays and Cast (layouts, scale, brightness, TV) | `bxos display`, `bxos cast`; the panel is `noctalia msg panel-toggle bxos/connect:display` | `Super+Ctrl+D`, the Display tile in Quick settings |
| Clock, weather and time zones | `bxos weather`, `bxos time`; the panel is `noctalia msg panel-toggle bxos/connect:datetime` | click the clock, `Super+Alt+W` |
| Ports and Force Quit | `bxos ports`, `bxos forcequit`; the panel is `noctalia msg panel-toggle bxos/forcequit:panel` | Security center Exposure page, `Super+Alt+Escape` |
| Quick settings tiles (choose, order, your own) | `bxos quick`; the panel is `noctalia msg panel-toggle bxos/quick:panel` | the sliders icon on the bar |
| Force quit | `bxos forcequit` | `Super+Alt+Escape` |
| Overview | `bxos overview` | `Super+Ctrl+Up` |
| Minimize / restore | `bxos window minimize\|restore` | `Super+H` / `Super+Shift+H` |
| Maximize | (key binding) | `Super+M` |
| Snap to a half | `bxos window snap left\|right\|top\|bottom` | `Super+Alt+` arrows |
| Center a floating window | (key binding) | `Super+Alt+Shift+C` |
| Last workspace | (key binding) | `Super+Ctrl+Tab` |
| Window / workspace to another monitor | (key binding) | `Super+Ctrl+Shift+` / `Super+Alt+Shift+` arrows |
| Next layout on this workspace | (key binding) | `Super+Shift+J` |
| Narrower / wider column | (key binding) | `Super+Minus` / `Super+Equal` |
| Quake console | `bxos window quake`, `window quake send` | `Super+Shift+Grave` / `Super+Ctrl+Grave` |
| Private browser window | `bxos browser private [URL]` | `Super+Alt+Shift+B` (Mac style `Super+Shift+N`) |
| File manager in this folder | `bxos files here [DIR]` | `Super+Alt+Shift+F` |
| Lock | `bxos system lock` | `Super+Ctrl+L` |
| Pull-down AI shell | `bxos ai shell` | ``Super+` `` |


The quake console is the special workspace `qconsole`: the first press starts your default terminal on it. The private window uses the default browser (`bxos default browser`). The webcam preview needs `mpv`, and recording with audio needs `pactl`.

Night shift runs `wlsunset` with your time zone's sunrise and sunset (no network lookup).


## Trackpads and Apple devices

`bxos input gestures --yes` sets up three-finger swipes (workspaces, overview) with `libinput-gestures`. `bxos input doctor` checks Magic Mouse and Magic Trackpad support (the kernel driver, loaded or built in, Bluetooth, the `input` group). `bxos input status` finds Apple Magic and Logitech devices and `bxos input offer` installs the helpers for them (Solaar for Logitech, libratbag and Piper for gaming mice, upower): see [Mice, trackpads and keyboards](input.md). For Option-key characters like a Mac, pick the **English (US, Macintosh)** keyboard layout in the wizard. `bxos airplay on` starts an AirPlay receiver.

## Hot corners

Rest the pointer in a screen corner to run an action. The defaults are Mac-like: top left the overview, top right the notifications, bottom left the desktop, bottom right the lock screen. Change any corner (they are Noctalia's hot corners):

```bash
bxos hotcorners                                      # what each corner does
bxos hotcorners set top-left=launcher bottom-right=lock --yes
bxos hotcorners off --yes
```

Actions: `none`, `overview`, `notifications`, `desktop`, `lock`, `launcher`, `agents`, `themes`.

## Screensaver

After 2.5 minutes idle, BXOS art in your theme's colours fills every monitor; after 5 minutes the screen locks. Any key or mouse move closes it. Six effects take turns, a minute each: a gradient sweeping across BXOS, the BxOS mark with a glint, BoxLang code rain, a drifting clock, a starfield and your own logo.

```bash
bxos screensaver preview              # try it in this terminal (preview clock for one effect)
bxos screensaver                      # the settings and the effects
bxos screensaver set screensaver=300 lock=600 --yes
bxos screensaver set effects=clock,stars --yes
bxos screensaver logo text ACME --yes # or: logo image ~/Pictures/logo.png, logo reset
bxos screensaver off --yes            # no screensaver; the lock stays
```

Noctalia runs it as an idle behavior, and a video or **Stay awake** holds it off. It is also in the menu (*System > Screensaver*) and on the Control Center's Look page.

## Boot splash

`bxos setup boot --yes` puts the BxOS splash on the boot screen (Plymouth): the BxOS mark fades in over a soft glow while the dots pulse, and an encrypted disk asks for its password on the same screen. It shows the plan first, keeps a backup of `/etc/mkinitcpio.conf`, and adds `quiet splash` to the kernel command line of Limine, GRUB or systemd-boot (a copy of each file it edits is kept as `FILE.bxos-backup`; a loader it does not know is left alone and the plan says where to add the words). `bxos setup undo boot --yes` puts the previous theme and those files back. The installer runs this for you.

### Sounds

BxOS has its own sound theme, made from KDE's Ocean and Ubuntu's Yaru (CC-BY-SA-4.0, credits in `/usr/share/sounds/bxos/CREDITS.md`), and a startup sound that plays while the boot splash shows. `bxos setup sounds --yes` installs both and makes BxOS the sound theme; `bxos setup boot` turns the startup sound on too, unless you turned it off.

- `bxos setup sounds status` shows the theme, the installed themes, the sound card and whether the startup sound is on.
- `bxos setup sounds theme ocean --yes` switches theme (`bxos`, `ocean`, `freedesktop`, any installed theme, or `off` for no event sounds).
- `bxos setup sounds startup off --yes` turns the startup sound off and keeps the theme.
- `bxos setup sounds play dialog-error` plays one event; `play startup` plays the startup sound.
- `bxos setup undo sounds --yes` puts the previous theme back and removes the startup sound.

The startup sound plays straight through ALSA, so it needs no login. A machine without a sound card (most VMs) stays silent.

<video src="../../assets/clips/boot-splash.webm" poster="../../assets/screenshots/boot-splash.webp" autoplay loop muted playsinline width="100%"></video>

### The disk unlock screen

On an encrypted disk the password prompt gets its own screen: the BxOS logo top left, a locked disk, "Unlock your disk" and a rounded field with one dot per character. A wrong password turns the disk and the field red, shakes them and says so; the right one opens the padlock and the splash takes over. `bxos login status` tells you whether your root disk is encrypted, and `bxos setup boot` says in its plan whether you will see this screen. On a disk that is not encrypted there is no prompt, so there is nothing to show.

![Waiting for the password](../../assets/screenshots/boot-unlock.webp)

![A wrong password](../../assets/screenshots/boot-unlock-wrong.webp)

![The padlock opens](../../assets/screenshots/boot-unlock-open.webp)

Plymouth's script plugin has no clock, battery or keyboard-layout information, so this screen has none of them (the login screen shows the layout). It also has no callback for a refused password: the screen treats a prompt that comes back with an emptied field straight after a longer entry as one. The images above are drawn from the same image files at the same positions as the real screen.


Look and hardware have their own pages: [Appearance](../customize/appearance.md) for the bar, dock, windows and fonts, and [Displays, power and time](system.md) for monitors, laptop power and the time zone. The [menu](menu.md) has all of it as one menu.

Next: [The menu](menu.md), [Shortcuts](shortcuts.md), [Appearance](../customize/appearance.md).

## Login screen

`bxos login enable --yes` installs the BxOS login screen (the installer runs it for you). BxOS follows CachyOS's Hyprland + Noctalia edition: **greetd** starts **Noctalia Greeter**, which draws the login screen. It shows a user picker, a password field, a session selector (BxOS is preselected) and power buttons for Suspend, Restart and Shut down. There is no Qt theme, no SDDM and no sudo helper to maintain.

`setup hyprland` installs `greetd`, `noctalia-greeter`, `polkit` and `accountsservice` (avatars). `login enable` points greetd at `noctalia-greeter-session`, disables any other display manager so they do not fight over the login screen, enables greetd, and writes `/var/lib/noctalia-greeter/greeter.toml` with the BxOS session pinned and the upstream Noctalia logo hidden. It leaves the user picker alone, so other accounts can still log in.

`bxos theme set` calls `bxos login sync`, which sends `noctalia msg greeter-sync`: the wallpaper, palette, theme mode and font follow the active BxOS theme. Wrong-try counting and account lockout are handled by PAM/faillock in the greeter, not by BxOS.

| Command | What it does |
|---|---|
| `bxos login status` | Which login manager is installed, which display manager runs, and whether the BxOS session is pinned |
| `bxos login enable --yes` | Installs greetd and Noctalia Greeter if needed, makes greetd the display manager, pins the BxOS session |
| `bxos login sync` | Copies the active theme to the greeting screen (`theme set` runs it) |
| `bxos login disable --yes` | Stops greetd, restores the previous display manager and removes what enable added |
| `bxos login autologin on --yes` | Encrypted disks only: skip the password step, because the disk password was already typed at boot |
| `bxos login autologin off --yes` | Brings the password step back |

## Lock screen

Noctalia draws the lock screen; BxOS gives it the same look as the rest of the shell. `bxos theme set` writes the BxOS lock-screen keys into Noctalia's settings layer: a soft `surface` tint, blur, three transitions (fade, wipe, zoom) and an empty `lockscreen.wallpaper`, so the lock screen uses the theme's own wallpaper and palette. Fresh installs get the same settings in `~/.config/noctalia/config.toml`.

Fingerprint, idle timing and Do Not Disturb stay yours: BxOS only touches `lockscreen.fingerprint` (`bxos security fingerprint`) and the idle lock (`bxos screensaver`). The lock screen has Noctalia's own session buttons (Suspend and Lock; Reboot and Shut down are in the session menu), and it does not offer a user switcher.

### Automatic login on an encrypted disk

If your root disk is encrypted you already type a password at boot, and the login screen asks for another one right after it. `bxos login autologin on --yes` removes the second one by adding greetd's `[initial_session]` (your user and the BxOS session) to `/etc/greetd/config.toml`, with a backup. It is refused on a disk that is not encrypted, because then the login password is the only lock. Your keyring (GNOME Keyring or KWallet) is normally unlocked by your login password, so it will not unlock by itself and apps that need it ask for its password the first time. The lock screen stays on: the idle lock, the lock key and the hot corner still ask for your password. `bxos login autologin off --yes` removes the section and puts the prompt back.
