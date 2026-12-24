#!/bin/bash
# Compiles the watch face for the Fenix 8 Solar 47 mm.
set -euo pipefail
cd "$(dirname "$0")"

device=fenix8solar47mm
key=../watch/developer_key.der
if [ ! -f "$key" ]; then
    echo "Run ../watch/build.sh first: the face is signed with the same key as the app." >&2
    exit 1
fi

sdk="$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")"
java="$(brew --prefix openjdk@21 2>/dev/null)/bin"
if [ -x "$java/java" ]; then export PATH="$java:$PATH"; fi

mkdir -p bin
"$sdk/bin/monkeyc" -f monkey.jungle -d "$device" -o "bin/faro-face-$device.prg" -y "$key" -w -l 3 "$@"
echo "Built face/bin/faro-face-$device.prg"
