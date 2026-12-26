#!/bin/sh
# Two real `see-screen watch` processes against a stand-in for the app, on a private channel.
set -eu
cd "$(dirname "$0")/.."
export SEE_SCREEN_CHANNEL="test$$"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -o "$tmp/host" Sources/see-screen/Remote.swift Sources/see-screen/Receivers.swift Tests/watch-host/main.swift
bin=.build/debug/see-screen
"$tmp/host" >"$tmp/ready" & host=$!
for _ in $(seq 100); do [ -s "$tmp/ready" ] && break; sleep 0.1; done
"$bin" watch --name one --timeout 4 >"$tmp/one" & one=$!
"$bin" watch --name two --timeout 20 >"$tmp/two" & two=$!
wait $one; wait $two; wait $host
grep -qx '(no screenshot)' "$tmp/one"
grep -qx 'SCREENSHOT /tmp/a b.png' "$tmp/two"
echo "watch e2e: ok"
