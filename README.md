# Spotify TV Ad Mute (`admute`)

A lightweight POSIX shell script that runs directly on an Android TV / STB (`shell` user, no root required) to automatically mute Spotify TV ads based on `media_session` metadata, with optional auto-capture for discovering new sponsor patterns.

## Repository Contents

- `admute.sh` — Main STB daemon/loop script (LF line endings).
- `scrcpy-console.example.bat` — Example Windows launcher that checks/starts `admute.sh` over ADB before launching `scrcpy`.
- `.gitattributes` — Enforces `LF` for `.sh` scripts and `CRLF` for `.bat` launchers.
- `.gitignore` — Excludes runtime logs, PID/stop files, and local IP/launcher overrides.

## Quick Start

1. Push `admute.sh` to the STB:
   ```sh
   adb push admute.sh /data/local/tmp/admute.sh
   ```
2. Start it detached on the STB:
   ```sh
   adb shell "nohup sh /data/local/tmp/admute.sh >/dev/null 2>&1 &"
   ```
3. Check logs:
   ```sh
   adb shell cat /data/local/tmp/admute.log
   adb shell tail -n 30 /data/local/tmp/tracks.log
   ```
4. Stop cleanly (restores saved volume on exit):
   ```sh
   adb shell touch /data/local/tmp/admute.stop
   ```

## Configuration (Environment Variables)

- `METHOD` — `service` (default, fast `service call audio 7`) or `media` (fallback `media volume`).
- `AD_PATTERNS` — Pipe-separated metadata substrings (default: `", Spotify, "`).
- `AD_PATTERNS_FILE` — Optional path to a newline-delimited pattern file (`#` comments supported).
- `CAPTURE_ADS` — `1` (default) to log unique metadata changes to `tracks.log`, `0` to disable.
- `POLL`, `CLEAR_NEEDED`, `FADE_STEPS`, `FADE_DELAY` — Polling interval, unmute debounce count, and fade-in tuning.

## Notes & Limitations

- **Dynamic sponsors:** Third-party sponsor ads may not include `, Spotify, ` in metadata; use `tracks.log` to inspect candidates and add patterns locally.
- **Metadata delay:** Mute latency is bounded by when Spotify TV updates `media_session` metadata and by downstream HDMI/TV/AVR audio buffering.
- **Reboot persistence:** Processes in `/data/local/tmp` do not survive reboots unless triggered again by your launcher or automation.
- **Privacy:** `tracks.log` records playback metadata; keep runtime logs out of version control.