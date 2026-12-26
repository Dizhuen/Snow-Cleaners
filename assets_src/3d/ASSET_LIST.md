# 3D Asset Manifest — Snow Cleaners (`assets_src/3d/ASSET_LIST.md`)

**Статус:** M2 (актуализировано под архитектуру `rev-15-eb25d15`: без кубов, без прицепа, без тепловых люков)  
**Пайплайн:** `studio-3d-asset-pipeline` (`Dizhuen/blender-dev-studio`, Blender 5.3.1 → Godot 4.8 `.glb`)  
**Масштаб:** `1 BU = 1 м`, ось вверх `+Y` (в Godot), центровка по основанию `Z = 0` в Blender (`Y = 0` в Godot)  
**Визуальный стиль:** Чистый low-poly / stylized PBR с высоким контрастом для 2.5D-камеры сверху (угол 54°, FOV 28°) под мобильный рендерер `GL Compatibility` (`opengl3`).

---

## Список 3D-моделей MVP (10 ассетов)

| # | Slug | Template | Игровая роль | Габариты W × D × H (м) | Лимит трисов (`max_tris`) | Риг (`require_rig`) | Целевой путь в Godot |
|---|---|---|---|---|---:|---|---|
| 1 | `snow_shovel` | `hard_surface_prop` | Широкая совковая лопата с металлическим кантом и черенком (масштабируется 1:1 по ширине OBB `0.85 → 2.00 м`) | `0.85 × 0.52 × 0.55` | `600` | `false` | `res://assets/models/snow_shovel/snow_shovel.glb` |
| 2 | `snow_blower` | `hard_surface_prop` | Ручной шнековый снегоуборщик: красно-жёлтый корпус, ковш со шнеком, жёлоб выброса, рукоятки и 2 колеса (масштабируется 1:1 по ширине OBB `1.25 → 2.65 м`) | `1.25 × 0.66 × 0.95` | `1,800` | `false` | `res://assets/models/snow_blower/snow_blower.glb` |
| 3 | `unload_station` | `hard_surface_prop` | Станция выгрузки снега: снегоплавильный бункер с приёмной воронкой, трубой, стойкой маячка и основанием (визуально поддерживает закрытое и открытое состояния) | `1.50 × 1.50 × 2.35` | `1,600` | `false` | `res://assets/models/unload_station/unload_station.glb` |
| 4 | `player_cleaner` | `stylized_character` | Игрок: контрастная оранжевая зимняя куртка, шапка, ботинки и заметный каркас рюкзака-бака на спине | `0.70 × 0.60 × 1.65` | `2,500` | `false` | `res://assets/models/player_cleaner/player_cleaner.glb` |
| 5 | `helper_worker` | `stylized_character` | Помощник: узнаваемый силуэт в бирюзово-зелёной куртке с жёлтой каской/шапкой и компактным ранцем (контрастен игроку сверху) | `0.65 × 0.55 × 1.50` | `2,000` | `false` | `res://assets/models/helper_worker/helper_worker.glb` |
| 6 | `park_bench` | `environment_asset` | Дворовая/скверная скамейка из тёплого дерева и тёмного металла (Двор, Сквер) | `1.85 × 0.70 × 0.85` | `900` | `false` | `res://assets/models/park_bench/park_bench.glb` |
| 7 | `street_lamp` | `environment_asset` | Уличный фонарь в low-poly стиле с тёплым плафоном (Двор, Парковка, Сквер) | `0.55 × 0.55 × 3.60` | `800` | `false` | `res://assets/models/street_lamp/street_lamp.glb` |
| 8 | `parked_car_lowpoly` | `hard_surface_prop` | Припаркованный стилизованный автомобиль со снежной «шапкой» на крыше (Двор, Парковка) | `2.90 × 1.50 × 1.50` | `2,000` | `false` | `res://assets/models/parked_car_lowpoly/parked_car_lowpoly.glb` |
| 9 | `winter_planter` | `environment_asset` | Каменная клумба/кадка с заснеженной елью (ориентир и декор для Сквера и Двора) | `1.30 × 1.30 × 2.20` | `1,200` | `false` | `res://assets/models/winter_planter/winter_planter.glb` |
| 10 | `courtyard_porch` | `architectural_piece` | Входное крыльцо / арка с козырьком под снегом (Двор, Сквер) | `3.60 × 1.60 × 2.65` | `1,200` | `false` | `res://assets/models/courtyard_porch/courtyard_porch.glb` |

---

## Исключённые из манифеста устаревшие ассеты (удалены в v0.3.0)
- ~~`snow_chunk_mound`~~ — заменён на сглаженное деформируемое покрывало `160×128` (`SnowBlanketRenderer` + `snow_blanket.gdshader`) и процедурные бонусные сугробы `SnowMound`.
- ~~`snow_trailer`~~ — прицеп полностью удалён из игры.
- ~~`steam_manhole`~~ — тепловые люки заменены на кликабельные станции выгрузки `UnloadStation`.

---

## Общие ограничения производства (M2)

1. **Порядок выпуска:** строго по 1 модели (`snow_shovel` → `snow_blower` → `unload_station` → `player_cleaner` → `helper_worker` → `park_bench` → `street_lamp` → `parked_car_lowpoly` → `winter_planter` → `courtyard_porch`).
2. **Жёсткие ворота качества:** для каждой модели обязателен полный цикл `init -> build -> inspect` → визуальный осмотр всех 8 ракурсов `contact_sheet.png` + проверка `mesh_audit.json` (`overall_status == "PASS"`) → только после этого `import-godot`.
3. **Материалы и коллизии:** чистые PBR-материалы (совместимые с `GL Compatibility`); инструменты `snow_shovel` и `snow_blower` сохраняют точное масштабирование полотна 1:1 к ширине `OBB` при апгрейдах.
4. **Запрет на `.blend` в `godot/`:** исходники `brief.md`, `spec.json`, `build.py` и `.blend` хранятся исключительно в `assets_src/3d/<slug>/`, в `godot/assets/models/<slug>/` попадают только проверенные `.glb`.
