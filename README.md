<p align="center"><img src="docs/images/icon.png" alt="Isle app icon" width="128"></p>

<h1 align="center">Isle</h1>

A small macOS app that turns the notch at the top of your screen into a handy little island. Hover over the notch (or press <kbd>⌃ Space</kbd>) to open it.

## Features

- **Home** — a motivational quote that changes every 5 minutes, what's playing (Spotify, Apple Music, Safari, YouTube and more) with playback controls and a progress bar you can click or drag to jump within the song, and CPU / GPU usage, temperature and memory pressure. The island always opens on Home.
- **Lyrics** — the current line of the song under the notch, for Music and Spotify. Off by default; turn it on with the speech-bubble button next to the song on Home.
- **Heat tint** — the notch's edge glows orange, then red, while your Mac stays hot. Off by default; turn it on in Settings → General.
- **Nepali date** — today's Bikram Sambat date (e.g. मंसिर ६) in the menu bar; click it for the weekday and full date.
- **Activity circles** — keep awake, a timer, downloads in progress and your next meeting each get a small circle beside the notch, so the notch itself keeps your music. Click a circle to open it.
- **Calendar** — today's events.
- **Timer** — quick countdowns with a progress ring.
- **Pomodoro** — focus sessions with short breaks and a longer break after every 4, in the Timer tab. Change the lengths in Settings.
- **Clipboard** — text clipboard history (skips password managers).
- **Shelf** — drop files on the island to hold them for later, convert images to PDF, JPG, HEIC or PNG, or **compress** them — drop photos on *Compress* and pick a size: **Same look** gives the smallest file with no visible change (PNGs stay pixel-identical), or choose a max size (presets or a slider) and Isle finds the highest quality that fits, lowering resolution only when that measurably looks better than squeezing the full-size photo. Colour profile and metadata are kept, and the original is never touched.
- **Notes** — a quick scratchpad.
- **Camera** — a mirror to check how you look before a call.
- **Keep awake** — stop your Mac from sleeping while the cup icon is on.

### Glows & reminders

Small, quiet signals around the notch. They're all off until you turn them on: click the gear in the island, then open **Glows & reminders**.

- **Charge sweep** — plug in and a green line runs around the notch (or the open island, drawn thicker) to your battery level.
- **Low battery ember** — a small red dot pulses beside the notch when the battery is below 15% and not charging.
- **Copy blink** — the notch's edge flashes bright cyan when you copy text (never for password managers).
- **Scroll for volume** — scroll on the open island's top bar or Home tab. Needs an output whose volume the Mac can control.
- **Eye rest** — after 20 minutes of using the Mac, two dots appear under the notch for 20 seconds: time to look away.
- **Hour chime** — on the hour, the notch dips and shows the time, with no sound.
- **Night mode** — from 9 PM to 7 AM the island turns warm and dim.

## Requirements

- macOS 14 or later
- A Mac with a notch works best; on other Macs the island sits at the top of the screen.
- An Apple Silicon Mac (M1 or later) for the download. On an Intel Mac you'd have to [build it yourself](#build-it-yourself), which isn't tested, and temperatures won't show.
- On macOS 15.4 or later, showing what's playing in Safari, YouTube and other apps needs Apple's free Command Line Tools: run `xcode-select --install` in Terminal, then reopen Isle. Music and Spotify work without them.

## Install

### Download

1. Download `Isle-0.2.zip` from the [Releases](../../releases) page.
2. Unzip it and move `Isle.app` to **Applications**.
3. Open Isle.

#### "Isle" Not Opened?

Isle isn't notarized by Apple (that needs a paid developer account), so the first time you open it macOS shows this:

<img src="docs/images/blocked.png" alt="macOS dialog: “Isle” Not Opened. Apple could not verify “Isle” is free of malware." width="300">

This is expected. To open it anyway:

1. Click **Done** (not *Move to Trash*).
2. Open **System Settings → Privacy & Security** and scroll down to **Security**.
3. Next to **"Isle" was blocked to protect your Mac**, click **Open Anyway** and enter your password.
4. Open Isle again and click **Open**.

You only need to do this once.

<details>
<summary>Prefer Terminal?</summary>

Remove the "downloaded from the internet" flag, then open Isle normally:

```sh
xattr -dr com.apple.quarantine /Applications/Isle.app
```
</details>

### Build it yourself

Needs Xcode or the Xcode Command Line Tools (`xcode-select --install`).

Install or update with one command (run it again any time to get the latest version):

```sh
git clone https://github.com/yabeshlimbu/Isle.git ~/Isle 2>/dev/null || git -C ~/Isle pull; ~/Isle/build.sh install
```

It downloads Isle into `~/Isle` (or pulls the latest changes if it's already there), builds it, copies it to /Applications and launches it.

Or step by step:

```sh
git clone https://github.com/yabeshlimbu/Isle.git
cd Isle
./build.sh install    # builds, copies to /Applications and launches
```

`./build.sh` on its own just builds into `build/Isle.app`.

## Permissions

Isle asks for these only when you use the feature that needs them:

| Permission | Used for |
|---|---|
| Calendars | Showing today's events |
| Camera | The camera mirror |
| Downloads folder | Download progress circle |
| Automation (Music, Spotify) | Extra now-playing details and controls for those two apps |

## Things to know

- **Now playing** and **temperatures** use private macOS interfaces (`MediaRemote` and the HID thermal sensors). Apple doesn't document them, so a future macOS update could break them. If that happens Isle hides the missing info instead of crashing. This is also why Isle isn't on the Mac App Store.
- **YouTube in Safari** ignores seeking from outside the page, so dragging Isle's progress bar does nothing there. Control Center has the same problem. It works in Brave.
- Temperatures show the **hottest** sensor, so they can read higher than apps that show an average. To see every sensor, run `swift tools/sensors.swift`.
- Nothing leaves your Mac except the request for quotes to ZenQuotes and, only if you turn on lyrics, the title and artist of songs playing in Music or Spotify, sent to LRCLIB to find the lyrics. Spotify cover art is loaded from Spotify.

## Credits

Some quotes are provided by [ZenQuotes API](https://zenquotes.io/). Lyrics are provided by [LRCLIB](https://lrclib.net).

## License

[MIT](LICENSE)
