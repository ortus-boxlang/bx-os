---
title: Media player
order: 8
summary: A mini and a big media player with volume and mute for Spotify, browsers and mpv, on the bar and on Super+Ctrl+M.
---

# Media player

See what is playing and control it without leaving what you are doing. The bar shows the title of the current song, a click opens a small player that stays in the top right corner, and one more click makes it big. It works with any player that speaks MPRIS: Spotify, a video or music tab in Firefox or Chrome, mpv, VLC.

<video src="../assets/clips/media-player.webm" poster="../assets/screenshots/media-mini.webp" autoplay loop muted playsinline width="100%"></video>

## The bar and the mini player

The center of the bar shows a note and the title, "Lofi Beats to Study To - Chillhop". It shows only a dim note when nothing plays. **Click** it, or press `Super+Ctrl+M`, to open the mini player. **Scroll** over it to change the volume by 5.

![The media widget on the bar](../assets/screenshots/media-bar.webp)

![The mini player at the top right](../assets/screenshots/media-mini.webp)

The mini player is a small card with the cover, title, artist, previous, play or pause, next, a seek bar and a volume bar. It **stays** where it is: opening other panels, or clicking elsewhere, does not close it, so you can keep it beside your work. The X button or `Escape` closes it, the arrows button makes it big.

- **Seek:** click a spot on the top bar to jump there.
- **Volume:** click a spot on the bottom bar. The speaker button on its left mutes and unmutes, and the percentage is on the right.
- **Space** plays or pauses while the player has focus.

![Muted: the speaker is struck out and the bar is empty](../assets/screenshots/media-muted.webp)

![Paused: the play button replaces pause](../assets/screenshots/media-paused.webp)

## The big player

![The big player with a large cover and the list of players](../assets/screenshots/media-big.webp)

The arrows button opens the big player: a large cover, title, artist and album, the same controls, and one button for every player that is running (Spotify, Firefox, mpv). Click a name to control that player. The same button (now shrinking arrows) goes back to the mini player. The big player closes when you click outside it.

## When nothing plays

![Nothing is playing](../assets/screenshots/media-idle.webp)

The bar shows a dim note and the player says so. Start a song and it fills in within two seconds.

## Volume and mute

Volume and mute work on the **player's own volume**, like the slider inside Spotify, so the system volume (the volume icon on the bar) stays where it is. A player that has no volume of its own (some browser tabs) is controlled through the default output instead. Muting a player sets it to 0 and remembers the level; unmuting puts it back.

## On the command line

Everything the panel does is `bxrig media`:

```text
bxrig media                    what is playing
bxrig media play-pause         also play, pause, next, previous
bxrig media seek 90            go to 1:30
bxrig media seek +10           ten seconds on (seek back 10 goes back)
bxrig media volume 40          set the volume (volume +5, volume down 10)
bxrig media mute               toggle (mute on, mute off)
bxrig media players            the players that are running
bxrig media status --json      the same as data
```

`--player=NAME` controls one player (see `players`). The command line reads `-5` as an option, so decreases are words: `seek back 10`, `volume down 5`. It needs `playerctl` (`bxrig install playerctl`).

`status --json` returns `{ player, state, title, artist, album, art, position, length, volume, muted, volumeTarget }`: `state` is `playing`, `paused`, `stopped` or `none`; `position` and `length` are seconds; `art` is the cover as a file; `volumeTarget` says whether the volume is the player's or the system's.

## Notes

- Hyprland binding: `Super+Ctrl+M` runs `noctalia msg panel-toggle bxrig/media:mini`, and `bxrig media` when Noctalia is not running.
- On Plasma the bar is Plasma's: use `bxrig media` and its shortcuts, or the media keys.
- The mini player needs Noctalia's persistent panels (plugin API 43).
