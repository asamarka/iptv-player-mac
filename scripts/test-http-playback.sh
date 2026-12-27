#!/bin/bash
# Plays a small HLS stream over plain http:// with AVPlayer, from an app bundle using the given
# Info.plist. Fails if macOS blocks it. For CI: it adds a test hostname to /etc/hosts with sudo.
set -euo pipefail
PLIST="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
HOST=http-stream-test.example.com   # a real-looking name, because localhost can be exempt from ATS
PORT=8765
WORK="$(mktemp -d)"
mkdir "$WORK/www"

say -o "$WORK/tone.aiff" "This is a test stream for the player. It is only here to be played over plain H T T P."
afconvert -f adts -d aac "$WORK/tone.aiff" "$WORK/www/seg.aac"
printf '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:10\n#EXTINF:6.0,\nseg.aac\n#EXT-X-ENDLIST\n' > "$WORK/www/index.m3u8"

cat > "$WORK/probe.swift" <<'SWIFT'
import AVFoundation
let item = AVPlayerItem(asset: AVURLAsset(url: URL(string: CommandLine.arguments[1])!,
    options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "test"]]))
let player = AVPlayer(playerItem: item)
player.play()
let deadline = Date().addingTimeInterval(40)
while item.status == .unknown, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
switch item.status {
case .readyToPlay: print("PLAYS")
case .failed: print("FAILED: \(item.error! as NSError)")
default: print("TIMED OUT")
}
SWIFT
swiftc "$WORK/probe.swift" -o "$WORK/probe"

grep -q "$HOST" /etc/hosts || echo "127.0.0.1 $HOST" | sudo tee -a /etc/hosts >/dev/null
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/www" 2>"$WORK/server.log" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true' EXIT
for _ in $(seq 30); do curl -sf -o /dev/null "http://$HOST:$PORT/index.m3u8" && break; sleep 0.5; done

# Usage: probe <name> <plist>. Each bundle gets its own identifier so settings aren't shared.
probe() {
  local app="$WORK/$1.app"
  mkdir -p "$app/Contents/MacOS"
  cp "$WORK/probe" "$app/Contents/MacOS/IPTVPlayer"
  cp "$2" "$app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "app.iptvplayer.probe.$1" "$app/Contents/Info.plist"
  codesign --force --sign - "$app" 2>/dev/null
  "$app/Contents/MacOS/IPTVPlayer" "http://$HOST:$PORT/index.m3u8"
}

# With no ATS exception the stream must be blocked, or this test proves nothing.
cp "$PLIST" "$WORK/blocked.plist"
plutil -remove NSAppTransportSecurity "$WORK/blocked.plist"
blocked="$(probe blocked "$WORK/blocked.plist")"
echo "No exception:  $blocked"
[[ "$blocked" == *-1022* ]] || { echo "Expected macOS to block http:// here"; exit 1; }

# The combination the app used to ship with, shown for comparison.
cp "$PLIST" "$WORK/old.plist"
plutil -replace NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true,"NSAllowsArbitraryLoadsForMedia":true}' "$WORK/old.plist"
echo "Both keys:     $(probe old "$WORK/old.plist")"

actual="$(probe actual "$PLIST")"
echo "App settings:  $actual"
[[ "$actual" == PLAYS* ]] || { cat "$WORK/server.log"; exit 1; }
