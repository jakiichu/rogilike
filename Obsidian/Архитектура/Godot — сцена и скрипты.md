---
tags: [архитектура, godot]
---

# Godot — сцена и скрипты

Связано: [[Обзор архитектуры]] · [[Rust-ядро — модули]] · [[Кооператив и синхронизация]]

## Основные сцены и скрипты `game/presentation`

| Скрипт | Назначение |
| --- | --- |
| `garage.gd`, `game/garage.tscn` | гараж: стойки, движение, подсказки, инвентарь, манекен |
| `inventory.gd` | инвентарь гаража и боя, чертежи, выбор режима и карты |
| `talent_tree.gd` | экран талантов |
| `arena.gd`, `game/arena.tscn` | сборка сцены, ввод, режимы |
| `encounter.gd` | бой одиночного выезда, оружие, эффекты, переделки |
| `foundry_yard.gd`, `yard_radar.gd` | Свалка: геометрия, мини-карта |
| `foundry_boss.gd` | Клепатор |
| `district.gd` | процедурный район |
| `run_sites.gd` | точки добычи, сундуки, сирены, генератор |
| `chase_camera.gd` | камера от третьего лица |
| `goblin_visual.gd` | модель и анимации гоблина (локомоция) |
| `melee_arc.gd`, `melee_grip.gd` | дуга удара и хват оружия |
| `scrap_props.gd` | пропсы Свалки |
| `decks.gd` | выбор из вариантов (в т.ч. чертежи) |
| `pause_menu.gd` | меню паузы Esc |
| `coop.gd`, `snapshot_buffer.gd` | кооператив и сглаживание |
| `level_panel.gd` | выбор улучшений прокачки |
| `trial.gd` | трасса на время |

## `game/infrastructure`

| Скрипт | Назначение |
| --- | --- |
| `runner.gd` | движение: физика стены, наклон, лимит бега по стенам, `can_wall_run` |
| `lan.gd` | ENet-соединение, каналы, команды |
| `snapshot_stats.gd` | счётчик пропусков доставки |
| `talent_store.gd` | профиль талантов `user://talents_v1.cfg` |
| `trial_records.gd` | рекорды трассы `user://yard_v1.cfg` |
| `steam_controller.gd` | автоопределение Steam Controller и раскладки |

## Ресурсы

- `game/art/models/` — `goblin_rigged.glb` и прочие модели; клипы — только локомоция, см. [[Анимации — только локомоция]].
- `game/art/vfx/` — `melee_arc.gdshader`, `slash_gen.py`, спрайт слэша.
- `game/battle.gdextension` — привязка `game/bin/goblin_bridge.dll` (Windows x86-64).

## Тестовые скрипты в `game/`

`test_movement`, `test_trial`, `test_wall_slam`, `test_encounter`, `test_craft`, `test_district`, `test_garage`, `test_grip`, `test_controller`, `test_lan`, `test_snapshots`, `test_yard` — см. [[Тесты и проверки]].
