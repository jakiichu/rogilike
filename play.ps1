# Windows launch script for Goblin Overdrive.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$engine = if ($env:GODOT) { $env:GODOT } else { '.tools\Godot_v4.5.1-stable_win64_console.exe' }
if (-not (Test-Path $engine)) { $engine = 'godot' }

$cargo = if (Test-Path "$env:USERPROFILE\.cargo\bin\cargo.exe") { "$env:USERPROFILE\.cargo\bin\cargo.exe" } else { 'cargo' }
$toolchain = if (Test-Path "$env:USERPROFILE\.rustup\toolchains\stable-x86_64-pc-windows-gnu") { '+stable-x86_64-pc-windows-gnu' } else { $null }

& $cargo $toolchain build --manifest-path infrastructure/Cargo.toml --release --locked
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

New-Item -ItemType Directory -Force -Path game\bin | Out-Null
Copy-Item infrastructure\target\release\goblin_bridge.dll game\bin\goblin_bridge.dll -Force

if (-not (Test-Path game\.godot\extension_list.cfg) -or (Get-Item game\.godot\extension_list.cfg).Length -eq 0) {
    New-Item -ItemType Directory -Force -Path game\.godot | Out-Null
    Set-Content -Path game\.godot\extension_list.cfg -Value 'res://battle.gdextension' -Encoding utf8
}

$env:SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD = if ($env:SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD) { $env:SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD } else { '1' }
& $engine --path game @args
exit $LASTEXITCODE
