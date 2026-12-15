#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
stop_server() {
    if [ -n "${pid:-}" ]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        unset pid
    fi
}
trap 'stop_server; rm -rf "$work"' EXIT
clang -std=c11 -Wall -Wextra -Werror -fsanitize=address,undefined lan/power_filter/loopback.c -o "$work/server"
swiftc mobile/App/{GlowLink,Model}.swift mobile/Tests/Flex/main.swift -o "$work/client"
swiftc mobile/App/{GlowLink,Model,Controls,Probe,Bench}.swift mobile/Tests/Flex/Flow.swift -o "$work/flow"
for client in client flow; do
    "$work/server" > "$work/log" &
    pid=$!
    for i in {1..60}; do
        kill -0 "$pid"
        if grep -q '127.0.0.1' "$work/log"; then break; fi
        sleep 0.1
    done
    grep '127.0.0.1' "$work/log"
    "$work/$client"
    kill -0 "$pid"
    stop_server
done

swiftc -D GLOW_MODEL mobile/App/{Update,WireUpdate}.swift mobile/Tests/Update/main.swift -o "$work/update"
"$work/update" mobile/App/Glow-RC9-lab.glow
