# Snow Cleaners — План разработки (`docs/PLAN.md`)

**Статус:** M2 в работе · **База:** `docs/GDD.md` v0.3 (`rev-15-eb25d15`) · **Движок:** Godot 4.8-stable (`GL Compatibility`, Jolt Physics 3D) + Blender 5.3.1

---

## 1. Актуальная архитектура (после M1 / v0.3.0)

- **Снег:** единое деформируемое покрывало `SnowBlanketRenderer` (`PlaneMesh` `128×104`, 1 draw call) + `RGBA8` heightmap `160×128` (`0.125 м/тексель`) + `snow_blanket.gdshader` (9-точечное гауссово сглаживание, органическая кромка, зерно снега, отвалы) + `SnowClumpPool` + `SnowParticlePool` + бонусные сугробы `SnowMound`.
- **Сбор:** мгновенный `OBB`-контакт строго по полотну лопаты (`0.85 → 2.00 м`) и ковша снегоуборщика (`1.25 → 2.65 м`), визуальное масштабирование 1:1, нормализация объёма по площади, плавное ненавязчивое замедление при толкании снега.
- **Выгрузка:** кликабельные станции `UnloadStation` (строго зонная авто-выгрузка, клик в радиусе `6.2 м`, ветка апгрейда `BRANCH_STATION_RADIUS`). Прицеп (`SnowTrailer`) и тепловые люки (`SteamManhole`) полностью удалены.
- **Защита от софтлока на 100%:** зоны под статичными пропами внутри арены исключаются из снежной сетки через `LocationConfig.prop_clear_positions`.

---

## 2. Прогресс майлстоунов (Hard Exit Gates)

| Майлстоун | Статус | Объём и Exit Gate |
|---|---|---|
| **M0 — Риск-прототип** | Done | Бенчмарк рендера снега под `GL Compatibility` (`opengl3`), зелёный CI. |
| **M1 — Вертикальный срез «Двор»** | Done (`rev-15-eb25d15`) | Полная локация «Двор», сглаженное покрывало `160×128`, мгновенный OBB-сбор, лёгкое замедление, 4 кликабельные станции, 6 сугробов `SnowMound`, фиксированный ключ подписи Android APK (`146 passed, 0 failed`). |
| **M2 (Часть 1) — 3D-ассеты и интеграция во «Двор»** | In Progress | 1) Синхронизация `GDD.md`, `PLAN.md`, `ASSET_LIST.md`.<br>2) Поштучное производство и аудит (`PASS`, осмотр 8 ракурсов `contact_sheet.png`) 3D-моделей в Blender 5.3.1 (`snow_shovel`, `snow_blower`, `unload_station`, `player_cleaner`, `helper_worker`, `park_bench`, `street_lamp`, `parked_car_lowpoly`, `winter_planter`, `courtyard_porch`).<br>3) Подключение проверенных `.glb` в `Player`, `HelperWorker`, `UnloadStation` и `CourtyardLevel` с сохранением масштабирования полотна 1:1 к OBB.<br>4) Тесты импорта GLB, зелёный CI и подписанный Android APK. |
| **M2 (Часть 2) — «Парковка», «Сквер» и базовые SFX** | Planned | 1) Локации `parking_level.tscn` и `square_level.tscn` с `prop_clear_positions` и цепочкой переходов Двор → Парковка → Сквер (перенос постоянного бонуса).<br>2) Базовые SFX через `AudioManager` (сбор снега, раскол наста, мотор снегоуборщика, выгрузка/монеты, открытие станции, завершение локации).<br>3) Тесты переходов локаций и SFX, зелёный CI и подписанный Android APK. |
| **M3 — Полировка и Android-готовность** | Planned | Проход `studio-game-feel`, проверка landscape aspect ratio (16:9 / 19.5:9 / 20:9), финальный `studio-critic-review` (0 P0/P1), регресс-бенчмарк. |

---

## 3. Детализация задач M2

- **M2-01:** Синхронизация `docs/GDD.md`, `docs/PLAN.md`, `assets_src/3d/ASSET_LIST.md` с `rev-15-eb25d15` + подключение моста Blender 5.3.1.
- **M2-02 .. M2-11:** Поштучная генерация, 8-ракурсная визуальная инспекция (`contact_sheet.png`), аудит `mesh_audit.json == PASS` и импорт 10 `.glb` моделей по `assets_src/3d/ASSET_LIST.md`.
- **M2-12:** Интеграция `.glb` моделей в `player.tscn`, `player_controller.gd`, `helper_worker.gd`, `unload_station.gd`, `courtyard_level.tscn` (сохраняя 1:1 масштабирование полотна лопаты/снегоуборщика и коллизии) + юнит-тесты загрузки GLB → релиз M2 Часть 1.
- **M2-13:** Реализация локаций «Парковка» (`parking_level.tscn`) и «Сквер» (`square_level.tscn`), `LevelManager` / цепочка переходов после 100% очистки с переносом постоянного бонуса, до 3 помощников, `prop_clear_positions` под всеми пропами.
- **M2-14:** Базовые процедурные/волновые SFX через `AudioManager` (хруст снега, наст, мотор, поток выгрузки/монет, открытие станции, победа) + тесты → релиз M2 Часть 2.

---

## 4. Ворота качества (Definition of Done)

- [ ] В начале отчёта указаны прочитанные `SKILL.md` и проверенные API.
- [ ] `make check` (`python3 tools/check_project.py` и `docs_search.py --self-test`) завершается с кодом `0`.
- [ ] `make test` (`res://tests/test_runner.tscn`) завершается с кодом `0` без `ERROR:` / `SCRIPT ERROR:`.
- [ ] Каждая 3D-модель имеет `mesh_audit.json -> overall_status == "PASS"` и визуально осмотрена по всем 8 ракурсам `contact_sheet.png` до импорта в `godot/assets/models/`.
- [ ] Бенчмарк Software-GL без регрессий; CI на GitHub Actions 100% зелёный; опубликован подписанный Android APK.
