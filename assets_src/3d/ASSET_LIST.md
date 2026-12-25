# 3D Asset Manifest — Snow Cleaners (`assets_src/3d/ASSET_LIST.md`)

**Статус:** Фаза 2 (на утверждение; генерация моделей начинается строго после утверждения геймплейного M1)  
**Пайплайн:** `studio-3d-asset-pipeline` (`Dizhuen/blender-dev-studio`, Blender 5.3.1 → Godot 4.8 `.glb`)  
**Масштаб:** `1 BU = 1 м`, ось вперёд `-Z` (в Godot), ось вверх `+Y`  
**Визуальный стиль:** Чистый low-poly / stylized PBR с высоким контрастом для камеры сверху (угол 54°, FOV 28°) под мобильный рендерер `GL Compatibility` (`opengl3`).

---

## Список 3D-моделей MVP (10 ассетов)

| # | Slug | Template | Игровая роль | Габариты W × D × H (м) | Лимит трисов (`max_tris`) | Риг (`require_rig`) | Целевой путь в Godot |
|---|---|---|---|---|---:|---|---|
| 1 | `snow_chunk_mound` | `environment_asset` | Единичный сугроб-призма для `MultiMeshInstance3D` (инстансится до 3,000 раз; цвет задаётся instance/material: белый рыхлый / голубой наст) | `0.56 × 0.56 × 0.50` | `120` | `false` | `res://assets/models/snow_chunk_mound/snow_chunk_mound.glb` |
| 2 | `player_cleaner` | `stylized_character` | Игрок: контрастная оранжево-жёлтая зимняя куртка, шапка, ботинки и заметный рюкзак-бак для снега на спине | `0.70 × 0.60 × 1.75` | `2,500` | `true` | `res://assets/models/player_cleaner/player_cleaner.glb` |
| 3 | `helper_worker` | `stylized_character` | Помощник: узнаваемый силуэт в бирюзовой/синей жилетке (отличается от игрока сверху) и компактный ранец | `0.65 × 0.55 × 1.65` | `2,000` | `true` | `res://assets/models/helper_worker/helper_worker.glb` |
| 4 | `snow_shovel` | `hard_surface_prop` | Широкая совковая лопата с металлическим кантом (инструмент для разбивания голубого наста) | `0.38 × 0.16 × 1.35` | `600` | `false` | `res://assets/models/snow_shovel/snow_shovel.glb` |
| 5 | `snow_blower` | `hard_surface_prop` | Ручной шнековый снегоуборщик: яркий корпус (красно-жёлтый), ковш со шнеком, жёлоб выброса, рукоятки и 2 колеса | `0.68 × 1.10 × 0.95` | `1,800` | `false` | `res://assets/models/snow_blower/snow_blower.glb` |
| 6 | `snow_trailer` | `hard_surface_prop` | Переносной прицеп-приёмник: открытый кузов для снега (внутри растёт горка), 2 колеса, дышло с рукояткой сцепки | `1.40 × 2.20 × 1.05` | `2,200` | `false` | `res://assets/models/snow_trailer/snow_trailer.glb` |
| 7 | `steam_manhole` | `hard_surface_prop` | Чугунный люк теплотрассы с рельефной решёткой (точка выхода пара под снегом) | `0.90 × 0.90 × 0.12` | `500` | `false` | `res://assets/models/steam_manhole/steam_manhole.glb` |
| 8 | `park_bench` | `environment_asset` | Дворовая/скверная скамейка из дерева и тёмного металла (препятствие для Двора и Сквера) | `1.80 × 0.70 × 0.85` | `900` | `false` | `res://assets/models/park_bench/park_bench.glb` |
| 9 | `street_lamp` | `environment_asset` | Уличный фонарь в low-poly стиле (ориентир масштаба и выразительные тени во Дворе и Сквере) | `0.45 × 0.45 × 3.60` | `800` | `false` | `res://assets/models/street_lamp/street_lamp.glb` |
| 10 | `parked_car_lowpoly` | `hard_surface_prop` | Припаркованный стилизованный автомобиль со снежной «шапкой» на крыше (ключевое препятствие для Парковки) | `1.90 × 4.20 × 1.55` | `2,000` | `false` | `res://assets/models/parked_car_lowpoly/parked_car_lowpoly.glb` |

---

## Общие ограничения производства (M2)

1. **Порядок выпуска:** строго по 1 модели (`snow_chunk_mound` → `snow_trailer` → `snow_shovel` → `snow_blower` → `steam_manhole` → `player_cleaner` → `helper_worker` → `park_bench` → `street_lamp` → `parked_car_lowpoly`).
2. **Жёсткие ворота качества:** для каждой модели обязателен полный цикл `init -> build -> inspect` → визуальный осмотр всех 8 ракурсов `contact_sheet.png` + проверка `mesh_audit.json` (`overall_status == "PASS"`) → только после этого `import-godot`.
3. **Материалы и коллизии:** чистые PBR-материалы (roughness/metallic, без тяжёлых 4K-текстур, совместимые с `GL Compatibility`); в Godot модели инстансятся с `scale = Vector3.ONE` и простыми Jolt `CollisionShape3D` (Box/Capsule/Cylinder), соответствующими габаритам таблицы.
4. **Запрет на `.blend` в `godot/`:** исходники `brief.md`, `spec.json`, `build.py` и `.blend` хранятся исключительно в `assets_src/3d/<slug>/`, в `godot/assets/models/<slug>/` попадают только проверенные `.glb`.
