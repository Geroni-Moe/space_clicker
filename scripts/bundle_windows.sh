#!/bin/sh
# Cross-compile a Windows release build as dist/VoidArmada.exe: one file, with
# the sprites, sounds, fonts and icon compiled in. Download and run it.
#
# Needs the MinGW-w64 toolchain and the Rust target:
#   brew install mingw-w64   (Debian/Ubuntu: apt install mingw-w64)
#   rustup target add x86_64-pc-windows-gnu
set -eu
cd "$(dirname "$0")/.."
TARGET=x86_64-pc-windows-gnu
cargo build --release --target "$TARGET"
mkdir -p dist
cp "target/$TARGET/release/void_armada.exe" dist/VoidArmada.exe
echo "wrote dist/VoidArmada.exe"
