#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
engine="${GODOT:-.tools/Godot_v4.5.1-stable_linux.x86_64}"
if [[ ! -x "$engine" ]]; then engine="${GODOT:-godot}"; fi
cargo build --manifest-path infrastructure/Cargo.toml --release --locked
mkdir -p game/bin
cp infrastructure/target/release/libgoblin_bridge.so "game/bin/new-$$.so"
mv "game/bin/new-$$.so" game/bin/libgoblin_bridge.so
if [[ ! -s game/.godot/extension_list.cfg ]]; then
    mkdir -p game/.godot
    echo "res://battle.gdextension" > game/.godot/extension_list.cfg
fi
# Accept Steam Input virtual pads even when launched outside the Steam client.
export SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD="${SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD:-1}"
exec "$engine" --path game "$@"
