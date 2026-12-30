#!/usr/bin/env bash
# Stage a runnable copy inside Flatpak Steam's own data directory.
set -eu
cd "$(dirname "$0")"
engine="${GODOT:-.tools/Godot_v4.5.1-stable_linux.x86_64}"
if [[ ! -x "$engine" ]]; then engine=$(command -v "${GODOT:-godot}"); fi
dest="${1:-$HOME/.var/app/com.valvesoftware.Steam/data/GoblinOverdrive}"
cargo build --manifest-path infrastructure/Cargo.toml --release --locked
mkdir -p "$dest/game/.godot" "$dest/game/bin"
cp -R game/{presentation,infrastructure,art,garage.tscn,arena.tscn,project.godot,battle.gdextension} "$dest/game/"
printf '%s\n' 'res://battle.gdextension' > "$dest/game/.godot/extension_list.cfg"
install -m 755 infrastructure/target/release/libgoblin_bridge.so "$dest/game/bin/libgoblin_bridge.so"
install -m 755 "$engine" "$dest/godot"
cat > "$dest/GoblinOverdrive" <<'LAUNCH'
#!/bin/sh
cd "$(dirname "$0")" || exit 1
export SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD=1
exec ./godot --path game -- steam-input "$@"
LAUNCH
chmod +x "$dest/GoblinOverdrive"
echo "$dest/GoblinOverdrive"
