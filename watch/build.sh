#!/bin/bash
# Compiles the app for one watch: ./build.sh fenix847mm
set -euo pipefail
cd "$(dirname "$0")"

device="${1:-fenix847mm}"
if [ ! -f source/Config.mc ]; then
    echo "Copy Config.mc.example to source/Config.mc and fill it in first." >&2
    exit 1
fi

garmin="$HOME/Library/Application Support/Garmin/ConnectIQ"
sdk="$(cat "$garmin/current-sdk.cfg")"
java="$(brew --prefix openjdk@21 2>/dev/null)/bin"
if [ -x "$java/java" ]; then export PATH="$java:$PATH"; fi

# Garmin needs every app signed. Keep this key: updates must use the same one.
if [ ! -f developer_key.der ]; then
    (umask 077 && openssl genrsa 4096 2>/dev/null | openssl pkcs8 -topk8 -nocrypt -outform DER -out developer_key.der)
    echo "Created developer_key.der"
fi

mkdir -p bin
"$sdk/bin/monkeyc" -f monkey.jungle -d "$device" -o "bin/faro-$device.prg" -y developer_key.der -w -l 3 "${@:2}"
echo "Built watch/bin/faro-$device.prg"
