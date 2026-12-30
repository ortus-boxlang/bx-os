---
title: Capture
order: 8
summary: Screenshots that copy and save themselves, an editor with arrows, text and blur, OCR, QR codes, a color picker and screen recording, from one panel on Super+Shift+5.
---

# Capture

Take a screenshot and it is on your clipboard and in a folder, with no clicks. Turn on **Edit first** and you get an editor before it goes anywhere. The same panel reads text, QR codes and colors off the screen and records the screen.

<video src="../../assets/clips/capture-panel.webm" poster="../../assets/screenshots/capture-panel.webp" autoplay loop muted playsinline width="100%"></video>

![The Capture panel](../../assets/screenshots/capture-panel.webp)

## Open it

<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>5</kbd> opens the Capture panel on Hyprland with Noctalia. Without Noctalia the same key opens a text menu (`bxos screenshot menu`). The panel closes itself before it captures, so it is never in the picture.

## Screenshot

**Screen**, **Region** and **Window** are also on `Super+Shift+3`, `Super+Shift+4` and `Print` (a region). What happens after the shot is set by three switches in the panel:

| Switch | What it does | Default |
|---|---|---|
| Copy to the clipboard | paste the picture anywhere right away | on |
| Save a file | writes a time-stamped PNG to `~/Pictures/Screenshots` | on |
| Edit first | opens the annotation editor before the picture is copied or saved | off |
| Preview card | a small card with Edit, Folder and Delete after a saved shot | on |

The keys and `bxos screenshot` use the same switches:

```bash
bxos screenshot settings                       # show them
bxos screenshot settings --copy=on --save=off  # copy only
bxos screenshot settings --edit                # always edit first
bxos screenshot settings --card=off            # no preview card
bxos screenshot settings --dir=~/Shots         # another folder
bxos screenshot region --edit                  # edit just this one
```

If copy, save and edit are all off, a screenshot would go nowhere, so the command says so and exits 2.

### The preview card

After a screenshot that was saved (and did not open the editor first), a small BxOS preview card appears at the top right with the picture, its file name and three buttons: **Edit** opens it in the annotation editor, the folder button shows it in your file manager, and the bin deletes it. It is separate from the full Capture panel, and Noctalia's screenshot notification is not shown.

<video src="../../assets/clips/preview-card.webm" poster="../../assets/screenshots/preview-card.webp" autoplay loop muted playsinline width="100%"></video>

Turn it off with the **Preview card** switch in the panel or `bxos screenshot settings --card=off`. It needs Noctalia and **Save a file** to be on, because the card shows the saved file.

### The editor

With Noctalia, **Edit first** opens its own inline editor on the frozen screen. Normal saved shots use `grim` so the BxOS preview card remains the only post-capture UI:

- **Draw:** arrow, line, rectangle, circle, brush, highlighter, text and numbered markers
- **Fix:** blur, crop, eraser, move, undo and redo
- **Style:** eight colors, three sizes, and outline, semi or solid fill
- **View:** zoom, capture a new region or a window
- **Backdrop:** a gradient behind the shot with padding, rounded corners and a shadow, in presets or following your theme
- **Finish:** Copy, Save or Done

Without Noctalia the picture is taken with `grim` and `slurp`, copied with `wl-copy` and saved with `tee`; there is no editor.

## Read from the screen

**Text** (OCR, tesseract), **QR code** (zbarimg) and **Color** (hyprpicker) each ask you to point at something, then copy the result to the clipboard. Color is also `Super+Print`.

## Record

Pick the area (the whole screen or a region you drag), the sound (none, what the speakers play, or the microphone) and a webcam corner, then **Start recording**. The panel closes and the recording runs. Stop it from the timer in the bar, or open the panel again, where **Start** becomes **Stop recording**.

![The Capture panel while recording](../../assets/screenshots/capture-panel-recording.webp)

The options you chose are remembered until the shell restarts. It is `bxos record start [--region] [--audio=desktop|mic] [--webcam=CORNER]` underneath, and `Super+Shift+R` still starts and stops a recording without the panel.

## The recording timer in the bar

While a screen recording runs, a red timer ("● 00:42") shows at the left of the bar's right side, on every bar layout. Click it to stop and save the recording. It disappears when the recording ends, however it was stopped.

<video src="../../assets/clips/recording-pill.webm" poster="../../assets/screenshots/recording-pill.webp" autoplay loop muted playsinline width="100%"></video>

`bxos record status --json` gives the same facts to your own scripts: `recording`, and while it runs `since` (epoch seconds), `seconds`, `file`, `region`, `audio` and `webcam`.

## Notes

The panel and the timer are the `bxos/capture` Noctalia plugin, enabled by default.
