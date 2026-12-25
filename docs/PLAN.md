# Snow Cleaners — План разработки (`docs/PLAN.md`)

**Статус:** Фаза 2 (черновик на утверждение) · **База:** `docs/GDD.md` v0.1 · **Движок:** Godot 4.8-stable (`GL Compatibility`, Jolt Physics 3D) + Blender 5.3.1

---

## 1. Матрица рисков (Risk Score Matrix)

`Score = Likelihood (1–5) × Impact (1–5)` (макс. `25`). Риски `>= 15` закрываются первыми в **M0**.

| ID | Risk Description | Category | L | I | Score | Spike / Mitigation | Kill / Pivot Trigger |
|---|---|---|---|---|---|---|---|
| **R-01** | Обновление до 3,000 ячеек сугробов + частицы роняют FPS на мобильном `GL Compatibility` (`opengl3`) | Tech | 4 | 5 | **20** | **M0 Spike:** сетка `PackedFloat32Array` + чанки `16×16` на `MultiMeshInstance3D` (dirty-flag per chunk) + `ObjectPool` частиц; прогон `benchmark_runner.tscn` | Если software-GL / 3,000 ячеек дают `> 33 ms/frame` на dirty-обновлении или > 20 draw calls — увеличить шаг сетки с `0.5 м` до `0.65 м` (~1,800 ячеек) |
| **R-02** | Буксируемый прицеп застревает в углах препятствий или мешает движению на тачскрине | Fun/UX | 4 | 4 | **16** | **M1 Proof:** мягкое следование прицепа за точкой сцепки (`CharacterBody3D` / скольжение) + мгновенная кнопка «Отцепить» + защита от застревания (авто-отцеп при разрыве > 4 м) | Если в плейтесте M1 прицеп цепляется чаще 1 раза/мин — перевести буксировку в мягкий «призрачный» режим без столкновений с мелкими пропами |
| **R-03** | Помощники либо бесполезны, либо превращают игру в AFK-кликер | Fun/Balance | 3 | 4 | **12** | Жёсткое правило: помощники убирают **только рыхлый снег**, не трогают наст/люки и останавливаются при полном прицепе; параметры в `.tres` | Если на Дворе помощник закрывает > 45% карты без участия игрока — снизить базовую скорость сбора помощника с `1.8` до `1.2 ед./с` |
| **R-04** | Авто-подбор инструмента на стыке наста и рыхлого снега «дёргается» туда-сюда | UX/Feel | 3 | 4 | **12** | Гистерезис переключения `0.25 с` + приоритет лопаты при наличии наста в конусе перед игроком + ручной override справа | Если ощущается дребезг анимации — увеличить гистерезис до `0.40 с` |
| **R-05** | Поиск последних 1–5% снега вызывает фрустрацию | Fun | 3 | 4 | **12** | Авто-подсветка контуром/маркерами при `>= 95%` + авто-дочистка ячеек с остатком `< 15%` | Если дочистка последних 5% занимает > 30 с — поднять порог авто-дочистки до `25%` и добавить стрелку к ближайшей ячейке |
| **R-06** | Бюджет 3D-ассетов из Blender раздувает сроки M2 или трисы под Android | Scope/Art | 3 | 3 | **9** | Строгий манифест `assets_src/3d/ASSET_LIST.md` (10 моделей, `snow_chunk_mound <= 120` трисов), выпуск строго по одной до `PASS` | При срыве сроков пропы (`park_bench`, `street_lamp`, `parked_car_lowpoly`) упрощаются до стилизованных low-poly форм < 500 трисов |

---

## 2. Строгий Cut List (MUST / SHOULD / CUT)

Правило: после утверждения **M1** добавление нового `MUST` требует переноса равноценного `MUST` в `SHOULD`/`CUT` (1-in-1-out).

- **MUST (Ядро MVP — без этого ломаются столпы или цикл):**
  - Сетка снега (`0.5 м`, рыхлый + плотный наст) на чанках `MultiMeshInstance3D` + счётчик `%` + авто-подсветка последних 5%.
  - Игрок (`CharacterBody3D` XZ), фиксированная 2.5D-камера (`FOV 28°`, угол `54°`), Android landscape touch-управление (плавающий джойстик слева, авто-работа с авто-подбором + ручное переключение + сцепка/выгрузка справа).
  - Лопата (бьёт наст в рыхлый `×1.5` и медленно собирает рыхлый) + ручной снегоуборщик (покупается за `120` монет, быстро собирает рыхлый), по 5 уровней.
  - Рюкзак игрока, буксируемый прицеп, выгрузка за монеты (`+10%` полный кузов), HUD-меню апгрейдов с `NumberFormatter` (`templates/ui_incremental`).
  - Помощники (найм 0→3, прокачка 5 ур., убирают только рыхлый снег и носят в прицеп).
  - Люки теплотрассы под снегом (пар-ориентир в радиусе `5.5 м` → растапливание круга сугробов).
  - 3 локации (Двор → Парковка → Сквер) и постоянные мультипликаторы за 100% (`×1.25`, `×1.35`, `×1.50`).
  - Пул частиц (`ObjectPool`) и базовые звуки (`AudioManager`: хруст снега, мотор, пар, монеты).
  - Финальные 3D-модели из Blender 5.3.1 (строго после утверждения M1, все с `mesh_audit.json == PASS`).
- **SHOULD (Полировка M3 — допустимо урезать при нехватке времени):**
  - Всплывающие цифры `+монеты` над прицепом и люками.
  - Мягкая микро-тряска камеры (`trauma^2`) при раскалывании наста и взрыве пара из люка.
  - Визуальное наполнение кузова прицепа и рюкзака (растущая горка снега внутри).
  - Следы шагов/колёс на тонком снегу.
- **CUT (Запрещено в MVP — Out of Scope):**
  - Сюжет, диалоги, враги, HP, таймеры поражения, QTE, мультиплеер, реклама, монетизация, система сохранений на M1, `RigidBody3D` на комки снега, портретная ориентация.

---

## 3. Последовательность майлстоунов (Hard Exit Gates)

| Майлстоун | Объём | Явный Exit Gate (ворота выхода) |
|---|---|---|
| **M0 — Риск-прототип (Spike)** | 1 изолированная сцена-бенчмарк: 3,000 ячеек снега на чанках `MultiMeshInstance3D` (рыхлый + наст) + `ObjectPool` частиц + симуляция массовой расчистки без аллокаций в `_physics_process`. | `make check`, `make test` и `benchmark_runner.tscn` (software-GL `opengl3`) зелёные; зафиксировано решение `KEEP / PIVOT` по R-01. |
| **M1 — Вертикальный срез на примитивах** | Полная локация **«Двор»** (только базовые геометрические примитивы): движение + touch HUD (landscape), лопата + покупка снегоуборщика, рюкзак + буксируемый прицеп + выгрузка, HUD-апгрейды, 1 люк теплотрассы, 1 помощник, подсветка последних 5%, 100% завершение и экран итога. | Двор проходится от 0% до 100% без софтлоков; все числа вынесены в `.tres`; `make check`, `make test` и аудит `studio-critic-review` пройдены (0 P0). |
| **M2 — 3D-ассеты (Blender 5.3.1) и контент MVP** | 1) `make setup-blender` и поштучная генерация 10 моделей по `assets_src/3d/ASSET_LIST.md` (`init -> build -> inspect -> визуальный осмотр 8 ракурсов -> PASS -> import-godot`).<br>2) Интеграция `.glb` в сцены.<br>3) Локации **«Парковка»** и **«Сквер»**, до 3 помощников, постоянные мультипликаторы (`×1.25`, `×1.35`, `×1.50`), базовые SFX через `AudioManager`. | Все 10 моделей имеют `overall_status == "PASS"` и осмотрены визуально; все 3 локации проходятся подряд; `make check` и `make test` зелёные. |
| **M3 — Полировка и Android-готовность** | Проход `studio-game-feel` (оседание сугробов, пар, частицы, звук, отклик кнопок), проверка безопасных зон/aspect ratio на landscape Android (16:9, 19.5:9, 20:9), финальный аудит `studio-critic-review` и регресс-бенчмарк. | 0 P0, 0 непринятых P1; нет регрессии FPS/RAM в `benchmark_runner.tscn`; CI-проверки и экспорт готовы. |

---

## 4. Атомарные задачи (6 полей, `<= 4` файла на задачу)

### Майлстоун M0 — Риск-прототип

```yaml
ID: M0-01
Goal: "Реализовать сетку данных снега (SnowGridData) и чанковый рендер MultiMeshInstance3D на 3,000 ячеек (рыхлый + наст) с dirty-флагами"
Files Allowed (<= 4):
  - godot/src/snow/snow_grid_data.gd
  - godot/src/snow/snow_chunk_renderer.gd
  - godot/src/snow/snow_config.tres
  - godot/tests/test_snow_grid.gd
Interfaces/Signals:
  - SnowGridData: damage_cell(idx, amount, is_shovel) -> Dictionary, get_clear_ratio() -> float
  - Emits EventBus / local signal `chunk_dirty(chunk_idx: int)` и `clear_ratio_changed(ratio: float)`
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат или сдвиг шага сетки до 0.65 м, если тест падает или есть SCRIPT ERROR
```

```yaml
ID: M0-02
Goal: "Подключить ObjectPool частиц снега и проверить 3,000 ячеек в benchmark_runner.tscn под GL Compatibility (opengl3)"
Files Allowed (<= 4):
  - godot/src/snow/snow_particle_pool.gd
  - godot/src/scenes/m0_snow_spike.tscn
  - godot/tests/benchmark_runner.tscn
  - godot/tests/test_runner.tscn
Interfaces/Signals:
  - SnowParticlePool.spawn_burst(world_pos: Vector3, is_crust: bool, count: int)
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
  - LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 1280x720x24" .godot-bin/godot --path godot --rendering-driver opengl3 res://tests/benchmark_runner.tscn
Rollback/Fail Trigger:
  - Если software-GL кадр при активной расчистке стабильно хуже целевого порога или есть утечка нод — срабатывает Pivot R-01
```

### Майлстоун M1 — Вертикальный срез «Двор» (на примитивах)

```yaml
ID: M1-01
Goal: "Настроить проект под Android landscape, скопировать NumberFormatter из templates/ui_incremental и создать ресурсы конфигурации локации и апгрейдов"
Files Allowed (<= 4):
  - godot/project.godot
  - godot/src/ui/number_formatter.gd
  - godot/src/data/upgrade_config.gd
  - godot/src/data/location_config.gd
Interfaces/Signals:
  - NumberFormatter.format_compact(value: float, decimals: int) -> String
  - Типизированные Resource-классы UpgradeConfig и LocationConfig
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot --import --quit
Rollback/Fail Trigger:
  - Откат при ошибках парсинга project.godot или сломанном старте сцен
```

```yaml
ID: M1-02
Goal: "Реализовать игрока (CharacterBody3D XZ по паттерну templates/2d_topdown), 2.5D-камеру (FOV 28°, 54°) и плавающий джойстик + правые кнопки HUD"
Files Allowed (<= 4):
  - godot/src/player/player_controller.gd
  - godot/src/player/player.tscn
  - godot/src/ui/virtual_joystick.gd
  - godot/src/ui/touch_controls.gd
Interfaces/Signals:
  - VirtualJoystick emits `direction_changed(dir: Vector2)`
  - TouchControls emits `tool_switched(tool_id: int)`, `auto_work_toggled(enabled: bool)`, `hitch_pressed()`, `unload_pressed()`
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат, если джойстик блокирует клики по HUD или есть ошибки ввода в headless
```

```yaml
ID: M1-03
Goal: "Реализовать инструменты (лопата + покупной снегоуборщик) с авто-подбором (гистерезис 0.25 с) и рюкзаком игрока"
Files Allowed (<= 4):
  - godot/src/player/tool_controller.gd
  - godot/src/data/balance_default.tres
  - godot/src/autoload/event_bus.gd
  - godot/tests/test_tools_and_economy.gd
Interfaces/Signals:
  - EventBus signals: `snow_collected(amount: float)`, `backpack_changed(current: float, max_cap: float)`, `active_tool_changed(tool_id: int)`
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат при несоответствии формулы crust -> loose (×1.5) или падении юнит-тестов
```

```yaml
ID: M1-04
Goal: "Реализовать переносной буксируемый прицеп, сдачу снега из рюкзака, выгрузку (+10% полный кузов) и HUD-меню апгрейдов"
Files Allowed (<= 4):
  - godot/src/entities/snow_trailer.gd
  - godot/src/entities/snow_trailer.tscn
  - godot/src/ui/upgrade_panel.gd
  - godot/src/ui/game_hud.tscn
Interfaces/Signals:
  - SnowTrailer emits `trailer_changed(current: float, max_cap: float)`, `trailer_unloaded(coins_earned: int, was_full: bool)`
  - UpgradePanel emits `upgrade_purchased(branch_id: StringName, new_level: int)`
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат при софтлоке экономики или застревании прицепа в тестах
```

```yaml
ID: M1-05
Goal: "Реализовать люк теплотрассы (пар в радиусе 5.5 м + растапливание круга), ИИ помощника (только рыхлый снег) и авто-подсветку последних 5%"
Files Allowed (<= 4):
  - godot/src/entities/steam_manhole.gd
  - godot/src/entities/helper_worker.gd
  - godot/src/snow/last_five_highlighter.gd
  - godot/tests/test_helper_and_manhole.gd
Interfaces/Signals:
  - SteamManhole emits `manhole_triggered(world_pos: Vector3, melted_cells: int, coins: int)`
  - HelperWorker использует `StateMachine` (`SeekSnow`, `ClearSnow`, `ReturnToTrailer`, `WaitTrailer`)
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат, если помощник трогает наст или не останавливается при полном прицепе
```

```yaml
ID: M1-06
Goal: "Собрать полную сцену «Двор» (примитивы), экран 100% завершения локации, встроенные шаги онбординга и сквозной тест прохождения"
Files Allowed (<= 4):
  - godot/src/scenes/courtyard_level.tscn
  - godot/src/scenes/level_controller.gd
  - godot/src/ui/onboarding_hint.gd
  - godot/tests/test_m1_vertical_slice.gd
Interfaces/Signals:
  - LevelController emits `location_completed(location_id: StringName, bonus_mult: float)`
Verification Command:
  - python3 tools/check_project.py
  - .godot-bin/godot --headless --path godot res://tests/test_runner.tscn
Rollback/Fail Trigger:
  - Откат, если Двор не доходит до 100% или `studio-critic-review` выявляет P0
```

### Майлстоуны M2 и M3 (укрупнённая разбивка; детализация в 6-field при входе в M2)

- **M2-01:** `make setup-blender` + чтение скиллов `.blender-studio/.agents/skills/`.
- **M2-02 .. M2-11:** Поштучное производство 10 моделей из `assets_src/3d/ASSET_LIST.md` (по 1 модели на итерацию: `init -> build -> inspect -> визуальный осмотр 8 ракурсов -> PASS -> import-godot`).
- **M2-12:** Замена примитивов в обёртках сцен на проверенные `.glb` + настройка контрастного освещения/материалов под `GL Compatibility`.
- **M2-13:** Создание локаций «Парковка» (`parking_level.tscn`) и «Сквер» (`square_level.tscn`) + цепочка переходов с постоянными мультипликаторами (`×1.25`, `×1.35`, `×1.50`) + до 3 помощников.
- **M2-14:** Базовые SFX (хруст снега, работа мотора, шипение пара, выгрузка/монеты) через `AudioManager`.
- **M3-01:** Проход `studio-game-feel` (плавное оседание сугробов, всплывающие числа, микро-тряска, отклик UI).
- **M3-02:** Проверка адаптации landscape HUD (16:9 / 19.5:9 / 20:9), `studio-critic-review` (0 P0/P1), финальный `benchmark_runner.tscn` и проверка CI.

---

## 5. Ворота качества (Definition of Done) для каждого майлстоуна

- [ ] В начале отчёта указаны прочитанные `SKILL.md` и проверенные через `docs_search.py` / `bpy_docs.py` API.
- [ ] `make check` (`python3 tools/check_project.py`) завершается с кодом `0`.
- [ ] `make test` (`res://tests/test_runner.tscn`) завершается с кодом `0` без `ERROR:` / `SCRIPT ERROR:`.
- [ ] Для 3D-моделей (M2): каждая модель имеет `mesh_audit.json -> overall_status == "PASS"` и визуально осмотрена по всем 8 ракурсам `contact_sheet.png`.
- [ ] Проведён самоаудит по `studio-critic-review`; нет незакрытых P0/P1.
- [ ] Нет фич сверх утверждённого майлстоуна.
