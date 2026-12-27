# IPTV Player for macOS

A native Mac app for watching IPTV playlists you have access to: your provider's M3U link, your own
streams, or free public lists such as [iptv-org](https://github.com/iptv-org/iptv). Built with SwiftUI
and Apple's AVKit player. It doesn't include any channels.

## Features

- Load an **M3U / M3U8 playlist** from a URL or a file on your Mac
- Optional **XMLTV guide** (`.xml` or `.xml.gz`) from a URL or file; picked up automatically if the playlist names one (`url-tvg`)
- **Sidebar of groups**, **Favorites**, and **search**
- **Search what's on now** by show title or description, across all channels (needs a guide)
- **Now / next** programme with progress in the channel list and under the player
- **HLS** playback with native controls, **full screen** and **Picture in Picture**
- Per-channel **User-Agent / Referer** from `#EXTVLCOPT` lines
- Remembers the playlist, favorites and last channel; caches the playlist for fast start-up

### Keyboard

| Keys | Action |
| --- | --- |
| ↑ / ↓ in the channel list | Change channel |
| ⌘↓ / ⌘↑ | Next / previous channel (works in full screen) |
| ⌘D | Add or remove favorite |
| ⌘L | Hide or show the channel list |
| ⌘I | Hide or show the info bar |
| ⌘R | Reload playlist and guide |
| ⌘, | Settings |
| ⌃⌘F | Full screen |

## Build and run

You need **macOS 14 (Sonoma) or newer** and either Xcode 15+ or just the Command Line Tools.

1. Install the tools if you don't have Xcode: `xcode-select --install`
2. Build the app:
   ```bash
   cd iptv-mac
   ./scripts/build-app.sh
   ```
   With Xcode installed this makes a universal app (Intel and Apple silicon). With only the Command
   Line Tools, run `UNIVERSAL=0 ./scripts/build-app.sh` to build for your own Mac's chip.
3. Open it: `open "build/IPTV Player.app"`, or copy it to Applications:
   `cp -R "build/IPTV Player.app" /Applications/`

Apps you build yourself open normally. If you instead download a zipped build (for example from
GitHub Actions), macOS will block the first launch: right-click the app, choose **Open**, then **Open**
again, or run `xattr -dr com.apple.quarantine "/Applications/IPTV Player.app"`.

To work on it in Xcode, open `Package.swift` and run the `IPTVPlayer` scheme. Tests: `swift test`.

## Using it on a big monitor

Drag the window to the monitor, press ⌘L to hide the channel list and ⌃⌘F (or the player's full-screen
button) for full screen, then switch channels with ⌘↑ / ⌘↓.

## Stream formats

The app uses Apple's built-in player, so it plays what macOS plays: **HLS (`.m3u8`)**, MP4 and MP3/AAC.
It can't play MPEG-DASH (`.mpd`), raw MPEG-TS (`.ts`), MKV or FLV streams; the player says so when it
hits one. Most public and provider playlists use HLS.

## Where to get playlists

Use playlists you're entitled to watch: the M3U URL from a paid IPTV/TV provider, your own streams, or
free public lists. The **Try Free Public Channels** button fills in the iptv-org list
(`https://iptv-org.github.io/iptv/index.m3u`); smaller per-country lists such as
`https://iptv-org.github.io/iptv/countries/uk.m3u` load faster. Some streams in public lists are offline
or limited to certain countries.

## Project layout

```
Package.swift
Sources/IPTVCore/      Playlist + guide parsing (pure Foundation; also tested on Linux)
Sources/IPTVPlayer/    The SwiftUI app
Tests/IPTVCoreTests/   Parser tests
Resources/             Info.plist and icon used by build-app.sh
scripts/build-app.sh   Builds and ad-hoc signs "IPTV Player.app"
```
