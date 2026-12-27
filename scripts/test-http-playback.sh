#!/bin/bash
# Plays small HLS streams that use plain http:// with AVPlayer, from an app bundle with the given
# Info.plist. Fails if macOS blocks any of them. For CI only: it uses sudo to add test hostnames to
# /etc/hosts and to trust a throwaway certificate.
set -euo pipefail
PLIST="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
HOST=http-stream-test.example.com   # real-looking names, because localhost can be exempt from ATS
HOST2=http-redirect-test.example.com
PORT=8765
TLS_PORT=8766
WORK="$(mktemp -d)"
mkdir "$WORK/www"
sw_vers

say -o "$WORK/tone.aiff" "This is a test stream for the player. It is only here to be played over plain H T T P."
afconvert -f adts -d aac "$WORK/tone.aiff" "$WORK/www/seg.aac"
printf '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:10\n#EXTINF:6.0,\nseg.aac\n#EXT-X-ENDLIST\n' > "$WORK/www/index.m3u8"
printf '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS="mp4a.40.2"\nhttp://%s:%s/index.m3u8\n' "$HOST2" "$PORT" > "$WORK/www/master.m3u8"

openssl req -x509 -newkey rsa:2048 -nodes -days 30 -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
  -subj "/CN=$HOST" -addext "subjectAltName=DNS:$HOST" -addext "extendedKeyUsage=serverAuth" 2>/dev/null
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$WORK/cert.pem"

cat > "$WORK/server.py" <<'PY'
import functools, http.server, ssl, sys, threading
www, cert, key, host2, port, tls_port = sys.argv[1:]
class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/redirect.m3u8":
            self.send_response(302)
            self.send_header("Location", f"http://{host2}:{port}/index.m3u8")
            self.send_header("Content-Length", "0")
            self.end_headers()
        else:
            super().do_GET()
handler = functools.partial(Handler, directory=www)
tls = http.server.ThreadingHTTPServer(("", int(tls_port)), handler)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)
tls.socket = context.wrap_socket(tls.socket, server_side=True)
threading.Thread(target=tls.serve_forever, daemon=True).start()
http.server.ThreadingHTTPServer(("", int(port)), handler).serve_forever()
PY

cat > "$WORK/probe.swift" <<'SWIFT'
import AVFoundation
let item = AVPlayerItem(asset: AVURLAsset(url: URL(string: CommandLine.arguments[1])!,
    options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": "test"]]))
let player = AVPlayer(playerItem: item)
player.play()
let deadline = Date().addingTimeInterval(30)
while item.status == .unknown, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
switch item.status {
case .readyToPlay: print("PLAYS")
case .failed: print("FAILED: \(item.error! as NSError)")
default: print("TIMED OUT")
}
SWIFT
swiftc "$WORK/probe.swift" -o "$WORK/probe"

echo "127.0.0.1 $HOST $HOST2" | sudo tee -a /etc/hosts >/dev/null
python3 "$WORK/server.py" "$WORK/www" "$WORK/cert.pem" "$WORK/key.pem" "$HOST2" "$PORT" "$TLS_PORT" 2>"$WORK/server.log" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null || true' EXIT
for _ in $(seq 30); do curl -sf -o /dev/null "http://$HOST:$PORT/index.m3u8" && break; sleep 0.5; done
IP="$(ipconfig getifaddr "$(route -n get default | awk '/interface:/{print $2}')")"

CASES=(plain variant redirect https-redirect ip-address)
url_for() {
  case "$1" in
    plain) echo "http://$HOST:$PORT/index.m3u8" ;;
    variant) echo "http://$HOST:$PORT/master.m3u8" ;;
    redirect) echo "http://$HOST:$PORT/redirect.m3u8" ;;
    https-redirect) echo "https://$HOST:$TLS_PORT/redirect.m3u8" ;;
    ip-address) echo "http://$IP:$PORT/index.m3u8" ;;
  esac
}

# Usage: run_cases <name> <plist>. Each bundle gets its own identifier so settings aren't shared.
run_cases() {
  local app="$WORK/$1.app" pids=() c
  mkdir -p "$app/Contents/MacOS"
  cp "$WORK/probe" "$app/Contents/MacOS/IPTVPlayer"
  cp "$2" "$app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "app.iptvplayer.probe.$1" "$app/Contents/Info.plist"
  codesign --force --sign - "$app" 2>/dev/null
  for c in "${CASES[@]}"; do
    "$app/Contents/MacOS/IPTVPlayer" "$(url_for "$c")" > "$WORK/$1.$c" 2>/dev/null &
    pids+=($!)
  done
  wait "${pids[@]}" || true
  for c in "${CASES[@]}"; do printf '%-13s %-15s %.200s\n' "$1" "$c" "$(tr '\n' ' ' < "$WORK/$1.$c")"; done
}

cp "$PLIST" "$WORK/blocked.plist"
plutil -remove NSAppTransportSecurity "$WORK/blocked.plist"
# The two keys version 1.0 shipped with, shown for comparison.
cp "$PLIST" "$WORK/v1.plist"
plutil -replace NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true,"NSAllowsArbitraryLoadsForMedia":true}' "$WORK/v1.plist"

run_cases no-exception "$WORK/blocked.plist"
run_cases v1.0 "$WORK/v1.plist"
run_cases app "$PLIST"

# Without an exception the stream must be blocked, or this test proves nothing.
grep -q -- "-1022" "$WORK/no-exception.plain" || { echo "Expected macOS to block http:// without an exception"; exit 1; }
for c in "${CASES[@]}"; do
  grep -q '^PLAYS' "$WORK/app.$c" || { echo "The app's settings can't play: $c"; cat "$WORK/server.log"; exit 1; }
done
