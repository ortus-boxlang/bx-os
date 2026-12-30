---
title: Calendar and reminders
order: 5
summary: Your calendars on this machine, an agenda in the terminal and in the Clock panel, and reminders that pop up when it is time.
---

# Calendar and reminders

Use this page to see what is coming up without opening a browser, and to set reminders. BxOS keeps a copy of your calendars on this machine with [vdirsyncer](https://github.com/pimutils/vdirsyncer), shows what is coming up in the terminal and in the Clock panel, and pops up reminders you set.

## Try it

```bash
bxos pkg install vdirsyncer
bxos calendar add ical holidays webcal://example.org/holidays.ics
bxos calendar sync
bxos calendar agenda --days=3
```

<video src="../../assets/clips/calendar-cli.webm" poster="../../assets/screenshots/calendar-agenda.webp" autoplay loop muted playsinline width="100%"></video>

```mermaid
flowchart LR
  A["Google or iCal calendar"] --> B["vdirsyncer sync"]
  B --> C["Local .ics files"]
  C --> D["bxos calendar agenda"]
  C --> E["Clock panel"]
  S["Scheduler: calendar-sync"] --> B
```

The diagram shows how calendars are copied to your machine and where you read them.

## Add a calendar

| Kind | Add it with | Notes |
|---|---|---|
| An iCal address | `bxos calendar add ical NAME URL` | Any published `.ics` or `webcal://` address. Read only. |
| Google Calendar | `bxos calendar add google NAME --client-id=ID --client-secret-file=FILE` | Every calendar of the account. The first `bxos calendar sync`, in a terminal, opens Google's sign-in. |

For Google, create a project in the Google Cloud console, turn on the **CalDAV API**, and create an **OAuth client** of type **Desktop app**. Pass its client ID, and save its client secret in a file for `--client-secret-file`.

`bxos calendar` lists the calendars and how many events each has. `bxos calendar remove NAME --yes` forgets one and deletes its local copy; the calendar itself stays where it is.

## Set reminders

```bash
bxos remind "Call Ana" --in=30m
bxos remind "Stand up" --at=09:25              # today, or tomorrow when 09:25 has passed
bxos remind "Renew the domain" --at="2026-12-01 10:00"
bxos remind list
bxos remind "Stand up" --at="tomorrow 09:00"
bxos remind done 3                              # mark it finished, it stays in the list as done
bxos remind remove 3                            # forget it
bxos remind clear --done --yes                  # forget the finished ones
bxos remind clear --yes                         # forget all of them
```

`remind clear` without `--yes` only shows what it would forget (exit code 2).

`--in` takes minutes, hours and days: `45`, `30m`, `2h`, `1d`, `1h30m`.

![bxos remind list](../../assets/screenshots/remind-list.webp)

## See it in the Clock panel

The Clock panel has two tabs, **Clocks** and **Reminders**.

![The Clock panel with the Clocks tab](../../assets/screenshots/clock-clocks.webp)

On **Clocks**, under the world clocks, you see today's and tomorrow's events and the next three reminders, with **New** and **All** to jump to the Reminders tab. A reminder whose time has come is highlighted; its check button marks it done.

On **Reminders**, type what to be reminded about, pick a time (in 10 min, in 1 h, tonight 20:00, tomorrow 09:00, or **at…** for a time such as 14:30) and press Enter or **Add reminder**. "Tonight" hides itself after 20:00. Each reminder has a check button (done) and a cross (remove). **Clear all** asks twice before it forgets them.

<video src="../../assets/clips/reminders.webm" poster="../../assets/screenshots/clock-reminders.webp" autoplay loop muted playsinline width="100%"></video>

![The Reminders tab](../../assets/screenshots/clock-reminders.webp)

The key `Super+Ctrl+R` opens the Clock panel on the Reminders tab. Boxy can add, finish, remove and clear reminders too; finishing, removing and clearing ask for your approval first.

## Keep it up to date

With the [scheduler](scheduler.md) installed, adding a calendar adds the task **calendar-sync** (every 15 minutes) and adding a reminder adds the task **reminders** (every minute), which pops up each reminder once, as a notice that stays until you close it. Installing the scheduler later adds both when you already have calendars or reminders.

## Advanced

BxOS writes its own vdirsyncer configuration (`~/.config/bxos/vdirsyncer/config`, readable only by you), so a vdirsyncer setup of your own is not touched. The events are kept as `.ics` files in `~/.local/share/bxos/calendars`.

Next: [Scheduler](scheduler.md) · [AI agents](../ai/boxlang-agents.md)
