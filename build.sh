#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
xcrun clang -fobjc-arc -framework Foundation -framework CoreBluetooth -o build/le-audio-probe probe.m
echo "built build/le-audio-probe"
