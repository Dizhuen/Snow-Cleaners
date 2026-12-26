# 3D Asset Manifest — Snow Cleaners (`assets_src/3d/ASSET_LIST.md`)

**Статус:** M3 (проработанный зимний дворик: 18 проверенных 3D-ассетов + MultiMesh-окружение)  
**Пайплайн:** `studio-3d-asset-pipeline` (`Dizhuen/blender-dev-studio`, Blender 5.3.1 → Godot 4.8 `.glb`)  
**Масштаб:** `1 BU = 1 м`, ось вверх `+Y` (в Godot), центровка по основанию `Z = 0` в Blender (`Y = 0` в Godot)  
**Визуальный стиль:** Чистый matte-clay / low-poly stylized PBR с высоким контрастом для 2.5D-камеры сверху (угол 54°, FOV 28°) под мобильный рендерер `GL Compatibility` (`opengl3`).

---

## Список 3D-моделей (18 проверенных ассетов)

| # | Slug | Template | Игровая роль | Габариты W × D × H (м) | Лимит трисов (`max_tris`) | Риг (`require_rig`) | Целевой путь в Godot |
|---|---|---|---|---|---:|---|---|
| 1 | `snow_shovel` | `hard_surface_prop` | Широкая совковая лопата с металлическим кантом и черенком (масштабируется 1:1 по ширине OBB `0.85 → 2.00 м`) | `0.85 × 0.52 × 0.55` | `600` | `false` | `res://assets/models/snow_shovel/snow_shovel.glb` |
| 2 | `snow_blower` | `hard_surface_prop` | Ручной шнековый снегоуборщик: красно-жёлтый корпус, ковш со шнеком, жёлоб выброса, рукоятки и 2 колеса | `1.25 × 0.66 × 0.95` | `1,800` | `false` | `res://assets/models/snow_blower/snow_blower.glb` |
| 3 | `unload_station` | `hard_surface_prop` | Станция выгрузки снега: кирпичная печь-снегоплавильня с приёмной воронкой, углями и трубой | `1.50 × 1.50 × 2.35` | `6,000` | `false` | `res://assets/models/unload_station/unload_station.glb` |
| 4 | `player_cleaner` | `stylized_character` | Игрок: контрастная оранжевая зимняя куртка, шапка, ботинки и рюкзак-бак на спине (8 жёстких частей) | `0.70 × 0.60 × 1.65` | `2,500` | `false` | `res://assets/models/player_cleaner/player_cleaner.glb` |
| 5 | `helper_worker` | `stylized_character` | Помощник: снегоуборочный робот-пылесос с вращающимися щётками и маячком (6 жёстких частей) | `0.65 × 0.55 × 1.50` | `2,000` | `false` | `res://assets/models/helper_worker/helper_worker.glb` |
| 6 | `park_bench` | `environment_asset` | Дворовая/скверная скамейка из тёплого дерева и тёмного металла | `1.70 × 0.66 × 0.90` | `2,600` | `false` | `res://assets/models/park_bench/park_bench.glb` |
| 7 | `street_lamp` | `environment_asset` | Уличный фонарь в low-poly стиле с тёплым плафоном | `0.56 × 0.56 × 3.56` | `1,800` | `false` | `res://assets/models/street_lamp/street_lamp.glb` |
| 8 | `parked_car_lowpoly` | `hard_surface_prop` | Припаркованный стилизованный автомобиль со снежной «шапкой» на крыше | `1.59 × 2.72 × 1.42` | `3,200` | `false` | `res://assets/models/parked_car_lowpoly/parked_car_lowpoly.glb` |
| 9 | `winter_planter` | `environment_asset` | Каменная клумба/кадка с заснеженной елью | `1.23 × 1.23 × 2.17` | `2,200` | `false` | `res://assets/models/winter_planter/winter_planter.glb` |
| 10 | `courtyard_porch` | `architectural_piece` | Уютный двухэтажный фасад и каменное крыльцо с козырьком под снегом | `6.34 × 2.04 × 5.31` | `4,000` | `false` | `res://assets/models/courtyard_porch/courtyard_porch.glb` |
| 11 | `winter_pine_tree` | `environment_asset` | Многоярусная заснеженная ель для обрамления периметра (MultiMesh) | `2.37 × 2.37 × 3.39` | `2,200` | `false` | `res://assets/models/winter_pine_tree/winter_pine_tree.glb` |
| 12 | `snow_bush` | `environment_asset` | Заснеженный декоративный куст для садовой зоны и стен (MultiMesh) | `1.09 × 0.90 × 0.71` | `1,800` | `false` | `res://assets/models/snow_bush/snow_bush.glb` |
| 13 | `stone_wall_seg` | `environment_asset` | Модульный сегмент каменной стены со снежной шапкой (шаг 2.0 м, MultiMesh) | `2.06 × 0.43 × 0.89` | `2,000` | `false` | `res://assets/models/stone_wall_seg/stone_wall_seg.glb` |
| 14 | `wooden_fence_seg` | `environment_asset` | Модульный сегмент деревянного забора со снегом (шаг 2.0 м, MultiMesh) | `2.00 × 0.16 × 1.19` | `1,600` | `false` | `res://assets/models/wooden_fence_seg/wooden_fence_seg.glb` |
| 15 | `winter_cottage_facade` | `architectural_piece` | Тёплый кирпично-фахверковый зимний коттедж с заснеженной крышей, трубой и 5 светящимися окнами (северный фон) | `9.02 × 3.59 × 5.57` | `4,000` | `false` | `res://assets/models/winter_cottage_facade/winter_cottage_facade.glb` |
| 16 | `cozy_snowman` | `environment_asset` | Стилизованный снеговик с красно-золотым шарфом, морковкой, цилиндром и ветками | `0.97 × 0.72 × 1.48` | `2,500` | `false` | `res://assets/models/cozy_snowman/cozy_snowman.glb` |
| 17 | `garden_archway` | `architectural_piece` | Садовая деревянно-каменная арка-пергола со снежной шапкой и тёплым подвесным фонарём | `4.11 × 1.00 × 2.89` | `2,500` | `false` | `res://assets/models/garden_archway/garden_archway.glb` |
| 18 | `sculpted_snowbank` | `environment_asset` | Органичный многоуровневый сугроб-перемёт для периметра (MultiMesh, замена сферам) | `5.74 × 2.54 × 1.38` | `2,500` | `false` | `res://assets/models/sculpted_snowbank/sculpted_snowbank.glb` |
