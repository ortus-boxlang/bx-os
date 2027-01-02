---
title: Backups and BxTimeMachine
order: 2
summary: Save the whole machine and bring it back, keep layers of backups on a disk, a NAS or the cloud, and look through all of them on one screen.
---

# Backups and BxTimeMachine

Use this page to protect your setup, your system and your files, and to browse every backup on one timeline.

## Start in the System panel

Click the System icon in the bar and choose **Backups**.

![The Backups tab of the System panel: the whole machine is saved every day to an S3 server, with the buttons Back up now, Save to a file and Restore, then My files and System snapshots](../../assets/screenshots/backup-panel.webp)

1. Choose where your backups go: a disk, a NAS or the cloud.
2. Choose a passphrase, and write it down somewhere that is not this computer.
3. Press **Save and back up now**. From then on your machine is saved every day.

| To do this | Use |
|---|---|
| See how far a save is, or stop it | the bar on the **My whole machine** card |
| Choose your folders and files | **Choose folders** |
| Decide how long old backups stay, run a check, change the place or the passphrase | the gear |
| Keep your machine in one file | **Save to a file** |
| See every backup, go back to a day, or bring a file back | **Open BxTimeMachine** |

When a save fails, the card says why in plain words and has a button to fix it, for example **Enter a new key**. When a check finds damage, **Repair** first shows what can be saved and which files are gone.

![A save that is running, with the amount that is done, the time that is left and a Stop button](../../assets/screenshots/backup-progress.webp)

## Use the terminal

```bash
bxos backup machine         # what is saved of this whole machine, where and when
bxos backup status          # one line per kind: health, last run, next run, size
bxos timemachine            # every backup on one timeline
bxos backup config now      # a snapshot of your BxOS setup, right now
```

```mermaid
flowchart TD
  A["My BxOS setup"] --> A1["Config snapshots (BxOS)"]
  B["The whole system"] --> B1["snapper on Btrfs, Timeshift elsewhere"]
  C["My files"] --> C1["restic, encrypted"]
  C1 --> D["NAS, disk or cloud"]
  A1 --> C1
  A1 --> T["BxTimeMachine timeline"]
  B1 --> T
  C1 --> T
```

The diagram shows the three layers and that BxTimeMachine shows them together. Config snapshots also travel with your files, so any place protects them too.

| Layer | What it keeps | Tool |
|---|---|---|
| **My BxOS setup** | Your settings, config files and package list, a small snapshot you can restore in one command | BxOS itself |
| **The whole system** | Snapshots of the system before and after every update | snapper on Btrfs, Timeshift on other filesystems |
| **My files** | Projects, Documents and your SSH config, encrypted | restic, to a NAS, a disk or the cloud |

Everything shows a plan first and needs `--yes`. The setup wizard has a **NAS** page and a **Backups** page (local layers, backup apps and the copy somewhere else together).

## Back up to the cloud

You use your own account. Everything is encrypted on your computer before it is sent: the cloud company sees the size and when you save, but no names and no content. It may charge you for space and downloads.

![The list of cloud services: Google Drive, OneDrive, Dropbox and others with your browser, Backblaze, Amazon S3, DigitalOcean, Wasabi, Microsoft Azure and Google Cloud with a key, and your own SSH or S3 server](../../assets/screenshots/backup-clouds.webp)

| How you connect | Services |
|---|---|
| Sign in with your browser | Google Drive, OneDrive, Dropbox, pCloud, Box |
| Paste a key | Backblaze, Amazon S3, DigitalOcean, Wasabi, Microsoft Azure, Google Cloud |
| Your own server | SSH, or any S3 server |

The key page tells you where to make the key. BxOS tries it first and keeps only one that works.

```bash
bxos backup data places                                          # the places you have, and the ones you can add
bxos backup data sign-in drive --yes                             # opens your browser
bxos backup data connect backblaze --bucket=my-laptop-backup     # asks for the key, hidden
bxos backup data connect backblaze --bucket=my-laptop-backup --dry-run   # only tries the key
```

- **Keys you paste** are kept in your desktop keyring.
- **A browser sign-in** is kept by rclone in `~/.config/rclone/rclone.conf`, which only you can read. In Google Drive, BxOS sees only the files it makes itself.
- **On a new computer** you need two things: your cloud sign-in and your passphrase.

The first save takes long. After that only what changed is sent. If a save stops, the next one goes on from where it was.

## Save your whole machine

```bash
bxos backup machine setup --place=/run/media/me/disk --yes   # asks for a passphrase, then saves every day
bxos backup machine now --yes
bxos backup progress                     # how far a running save is
bxos backup stop                         # your older backups stay as they are
bxos backup machine list
bxos backup machine now --to=~/my-machine.bxos --yes         # or everything except your files in one file
```

The place is a folder, a disk, or the name of a place you added (see [Back up your files](#back-up-your-files)). The passphrase is the only thing you need on a new computer, besides the place itself.

> **Warning:** BxOS cannot recover the passphrase. Keep it somewhere that is not this computer.

| Saved | Never saved |
|---|---|
| Settings, also the ones of GTK apps | Screens and disks |
| Themes and wallpapers | Drivers |
| Fonts, icons and your own scripts in `~/.local/bin` | Browser and mail profiles |
| The lists of your VS Code extensions, Java and Node versions | Databases, containers and virtual machines |
| Wi-Fi and VPN connections with their passwords | Signing in without a password |
| NAS folders, firewall, login screen, time zone and language | |
| Background services: cloud folders, night light, power automation, timed tasks, and the ones you wrote | |
| Plugins: their address, exact version and settings; the code of the ones you are writing | Fingerprints |
| The list of apps and packages, Flatpak too | Passwords that other apps keep in the desktop keyring |
| Passwords and keys that BxOS keeps | The sign-ins of your coding assistants |
| Boxy and AI: your agents and what they remember, speech to text, and the list of your AI models | The AI models themselves |
| Your files, the folders you ticked | |

`--without=wallpapers,keys` leaves parts out, and `bxos backup machine schedule daily|weekly|off --yes` changes when it saves. A computer that was off catches up. Old saves are deleted for you, see [Old backups](#old-backups).

## Restore your machine

On a new computer, press **Restore my machine** on the first page of Setup. Later, press **Restore a machine from another place** in the Backups tab.

![The first page of Setup, with the buttons Get started, Restore my machine and Skip setup](../../assets/screenshots/welcome-restore.webp)

1. Say where your backup is: a NAS, the cloud, a file or a USB drive. Type the passphrase of the backup and press **Find my backups**.
2. Pick the day, and turn off what you do not want. Your files and AI models come back only when you choose them.
3. Type your administrator password when the window asks for it. It is needed to install your apps, and is not kept.

![Choosing the backup: a USB drive that was found, and the passphrase](../../assets/screenshots/restore-where.webp)

![What the backup has, with a switch for each part](../../assets/screenshots/restore-choose.webp)

You can keep using the desktop while it works. When the computer stops halfway, open the window again and press **Go on**. It may ask for the passphrase again.

![A restore that is running: each step, and how many apps are installed](../../assets/screenshots/restore-progress.webp)

At the end it lists what could not come back. **Undo** brings your settings of before back.

![The end of a restore, with two apps that are no longer in the repositories](../../assets/screenshots/restore-done.webp)

### In a terminal

```bash
bxos backup machine restore --from=/run/media/me/disk                # shows the plan, changes nothing
bxos backup machine restore --from=/run/media/me/disk --files --yes  # with your files
bxos backup machine restore --only=plugins,themes --yes
bxos backup machine restore --models=all --yes                       # download your AI models again too
bxos backup machine restore --continue --yes                         # after a stop, or to try failed steps again
```

What you have now is saved first, and the last lines say how to go back to it. Going back brings your settings back; apps that were installed stay.

- Plugins are downloaded and reviewed again. One with a danger, or with other code than you had, is not turned on.
- Boxy, your agents and the local AI are set up again. The ones that were on start again.
- AI models are not downloaded unless you choose them. The plan shows the size of each one. Take all with `--models=all`, or some with `--models=ID,ID`. They come last, so you can use the computer while they download.
- Sign in to Claude Code, Codex and your other coding assistants again. Voxtype may ask for its speech model again: `voxtype setup model`.
- An agent in a folder outside your home folder is not saved. The save and the restore both name it.
- Wi-Fi and VPN connections, the firewall and the login screen need your administrator password. The firewall only opens what was open; nothing that is open here is closed.
- Cloud folders, night light, power automation and your own services are turned on again when they were on.
- A key that has another value here stays as it is.
- When a file is here already with other content, both are kept: the one from the backup gets its date in the name. Use `--existing=replace` or `--existing=skip` to change that.
- When the backup is damaged, nothing is replaced. In your own files, only the damaged ones are missing, and they are listed.
- What could not come back, for example an app that is no longer in the repositories, is listed with the reason.

Sign out and in again when it is done.

## Old backups

Old backups are deleted after a save that worked. Choose how many stay behind the gear in the Backups tab, or here:

![Backup settings: how long old backups stay, the checks, and where the backups go](../../assets/screenshots/backup-settings.webp)

```bash
bxos backup cleanup                      # what is chosen, and the choices
bxos backup cleanup long --yes           # less, normal, long or everything
bxos backup cleanup custom --daily=10 --weekly=4 --monthly=12 --yes
bxos backup cleanup now --yes            # clean up now
```

| Choice | What stays |
|---|---|
| `less` | 7 daily, 2 weekly |
| `normal` (the default) | 7 daily, 4 weekly, 6 monthly |
| `long` | 14 daily, 8 weekly, 24 monthly |
| `custom` | your own numbers |
| `everything` | nothing is ever deleted |

Only the backups of this computer are touched, also when other computers use the same place. The newest one always stays. Nothing is deleted after a save that failed, or while a check has found a problem.

## Checks

BxOS looks after your backups by itself:

| When | What |
|---|---|
| After every save | Opens the new backup. |
| Every week | Looks whether anything is missing in the place. |
| Every month | Reads part of the saved data and compares it, another part each time. A disk or NAS is read in 12 parts, a place on the internet in parts of about 500 MB. |
| Every month | A practice restore: a few files are restored to a folder of their own, compared and deleted again. |

```bash
bxos backup check                        # how the checks ended
bxos backup check all                    # check now: structure, data, practice or all
bxos backup check --monthly-reading=off  # do not download data from places on the internet every month
```

When something is wrong you get a notification, the status turns to `warn`, and no old backup is deleted. Then run:

```bash
bxos backup repair        # shows what can be saved and which files are lost, changes nothing
bxos backup repair --yes
```

The repair rescues what can be read, saves this computer again so files you still have fill the holes, and only then takes the damaged parts out of old backups. A place that cannot be reached, for example a disk that is not connected, is no problem: it is checked later.

## See the status

```bash
bxos backup status
bxos backup status --json   # the same as data (the System panel in the bar reads it)
```

There is one row for each kind of backup: the **whole machine**, **config** snapshots, **system** snapshots (snapper) and **files** (restic). Each shows when it last ran, when it runs next (from its timer, or "before the next update" for config snapshots), its size (known for config snapshots only) and a health:

| Health | Meaning |
|---|---|
| `ok` | The newest backup is within the limit and the last run did not fail. |
| `warn` | It is older than the limit, the last run failed, a check found a problem, or restic is missing. |
| `none` | Nothing to judge yet: not set up, or never run. |

There is no separate "back up now" command: the row's own command does it, `backup machine now --yes`, `backup config now`, `backup snapshots create --yes` or `backup data run --all --yes` (the JSON says which in `action`).

## Go back with BxTimeMachine

Press **Open BxTimeMachine** in the Backups tab. Every dot is a backup.

![BxTimeMachine with one month of backups: a line for the whole machine, one for the system and one for your files, and a card that says what changed in the chosen backup](../../assets/screenshots/backup-timemachine.webp)

1. Choose **Day**, **Week**, **Month** or **Year**, then a dot. The card says what changed since the backup before it.
2. **Look inside** compares that day with now. You can bring back one part, for example only your shortcuts.
3. **Go back to this day** shows what will happen and asks first. What you have now is saved, and **Undo** brings it back.

![Look inside: the parts of the machine on the left, and the files that are different now on the right, with the button Bring this back](../../assets/screenshots/backup-look-inside.webp)

Choose a dot on the **My files** line to open the folders of that day and bring files back. When a file is still here, you keep both, unless you choose another answer. Apps and system settings need your administrator password, so they come back in a terminal. System snapshots are only shown here: to go back to one, choose it in the menu that shows when the computer starts.

```bash
bxos backup machine compare latest                                       # what changed since the last save
bxos backup data bring-back latest ~/Documents/report.odt --yes          # one file, back where it was
bxos backup data bring-back 1a2b3c4d ~/Pictures --to=~/old --yes
```

### In a terminal

```bash
bxos timemachine          # every backup on one timeline
bxos timemachine --local  # skip the network places so it opens at once
bxos timemachine --demo   # made-up data, nothing runs
```

Places are rows (the whole machine, system, config, each place your files go to, plain NAS copies) and time runs left to right, newest on the right. Points are coloured by how old they are (hourly, daily, weekly, monthly, yearly). The backup you choose is a card with older ones stacked behind it. Open one to browse its files, filter them, restore, export or send it to another place. Every change shows its plan first and runs only when you press `y`. Press `?` for the keys.

## Back up and restore your BxOS setup

```bash
bxos backup config now
bxos backup config list
bxos backup config diff 20261113T153000
bxos backup config restore 20261113T153000 --dry-run
bxos backup config restore 20261113T153000 --only=.config/hypr --yes
```

A snapshot is taken by itself before `update apply`, `system update`, `init`, `reinstall` and `refresh` (turn it off with `backup config auto off`). Restoring takes a safety snapshot of the present first. Secrets and SSH keys are never in a snapshot unless you add `--with-secrets`, which stores your secrets export, encrypted with a passphrase you type. `backup export config ID --to=FILE` writes a snapshot as one file to carry to another machine.

## Snapshot the whole system

```bash
bxos backup snapshots setup --yes     # snapper, 5 hourly, 7 daily, 2 weekly, 1 monthly; one before and after every pacman update
bxos backup snapshots list
bxos backup snapshots restore 12 /home/me/projects/app --dry-run
```

There is no automatic whole-system rollback: how to roll back a Btrfs root depends on how your subvolumes are laid out. Boot the snapshot from the boot menu and follow the Arch wiki's snapper page, or restore folders with `restore`.

## Back up your files

A **place** is where a restic repository lives. Add one, create it, back up, and schedule it:

```bash
bxos backup data target add spaces --type=s3 --endpoint=https://nyc3.digitaloceanspaces.com --bucket=mybackups --ask-keys
bxos backup data init spaces --yes
bxos backup data run --all --yes
bxos backup data schedule daily --yes
```

Access keys are typed hidden and go to your keyring; the repository password is made for you and kept there too, so keep a copy (`bxos secrets get BXOS_BACKUP_SPACES_PASSWORD --show`).

> **Warning:** Losing the repository password loses the backups. Keep a copy somewhere safe.

The schedule is a user timer: it skips on battery power, catches up after the computer was off, and tells you when a backup fails. `backup data restore ID --to=DIR` restores into a folder you name, never over your files by itself. `backup send ID --from=PLACE --to=PLACE` copies a snapshot to a second place (a NAS and the cloud, for a 3-2-1 setup), and `backup export data ID --to=FILE.zip` writes one as an archive.

### Choose folders and files

![Choosing folders: Documents, Pictures, Projects and the SSH keys are ticked, each with its size](../../assets/screenshots/backup-folders.webp)

Tick what should be saved. Hidden folders are off at first; the switch below the list shows them. **Skipped by itself** has the names that are never saved.

```bash
bxos backup data folders                       # your home folder, with what is saved of it
bxos backup data folders Documents --sizes     # inside a folder, with sizes
bxos backup data folders --hidden              # hidden ones too
bxos backup data tick Music ~/notes.txt
bxos backup data untick Documents/old
```

`[x]` is saved with everything in it, also what you add later. `[-]` is saved in part, `[ ]` is not saved. When you untick something inside a saved folder, only that is left out. When you tick something inside a folder that is left out, only that is saved. Your SSH keys have a row of their own.

Caches and `node_modules` are skipped. Change that list with `bxos backup data exclude add NAME` and `remove NAME`.

To keep files on a NAS, see [Your NAS](nas.md).

## Advanced

### Place types

`local` (a disk or folder), a NAS (see [Your NAS](nas.md)), `sftp`, `rest`, `s3` (AWS, DigitalOcean Spaces, Wasabi, MinIO), `b2` (Backblaze), `azure`, `gs` (Google Cloud Storage) and `rclone` (FTP, WebDAV and anything rclone speaks, set up with `bxos cloud configure`).

### Health limits

The limits are 30 days for config snapshots; 2 days for system snapshots while the snapper timeline timer is on (14 without it); and for files 6 hours with an hourly schedule, 2 days with a daily one and 14 days with none. The time of the last files backup is the one `backup data run` records for each place, so the status makes no network call. Timeshift keeps its own schedule and its last run is not read.

Next: [Your NAS](nas.md) · [Scheduler](scheduler.md) · [Move to another machine](export-import.md)
