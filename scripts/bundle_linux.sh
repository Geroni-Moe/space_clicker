#!/bin/sh
# Build a Linux release as dist/VoidArmada-linux-x86_64.tar.gz, holding the one
# void_armada binary (assets compiled in). The archive keeps the executable
# bit, which a bare downloaded file would lose. Extract and run ./void_armada.
#
# Build deps (Debian/Ubuntu):
#   apt install pkg-config libasound2-dev libudev-dev libwayland-dev libxkbcommon-dev
set -eu
cd "$(dirname "$0")/.."
cargo build --release
mkdir -p dist
rm -f dist/VoidArmada-linux-x86_64.tar.gz
tar -C target/release -czf dist/VoidArmada-linux-x86_64.tar.gz void_armada
echo "wrote dist/VoidArmada-linux-x86_64.tar.gz"
