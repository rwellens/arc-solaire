#!/usr/bin/env bash
# Builds the watch face (default: epix Pro 47 mm): ./build.sh [device]
set -euo pipefail
cd "$(dirname "$0")"

device="${1:-epix2pro47mm}"
cfg="$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg"
if [[ ! -f "$cfg" ]]; then
  echo "Connect IQ SDK not found: install it with the SDK Manager (see README)." >&2
  exit 1
fi
sdk="$(tr -d '\n' < "$cfg")"

# Personal signing key, generated once, never committed.
if [[ ! -f developer_key.der ]]; then
  openssl genrsa -out developer_key.pem 4096 2>/dev/null
  openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt
fi

mkdir -p bin
"$sdk/bin/monkeyc" -d "$device" -f monkey.jungle -o bin/ArcSolaire.prg -y developer_key.der -w
echo "OK: bin/ArcSolaire.prg"
