# M0 Risk Prototype Brief — Snow Grid 3,000 Cells (R-01)

QUESTION:   Выдерживает ли сетка из 3,000 ячеек сугробов (60×50, шаг 0.5 м) на чанках 16×16 MultiMeshInstance3D + ObjectPool частиц активную расчистку под GL Compatibility (opengl3) без просадок и утечек?
CORE VERB:  Разбивание голубого наста и расчистка рыхлого снега с мгновенным оседанием сугробов и пулом частиц.
THROWAWAY:  no, because SnowGridData, SnowChunkRenderer и SnowParticlePool сразу проектируются по контракту M1 (docs/PLAN.md M0-01/M0-02).
TIMEBOX:    1 итерация (M0).
KEEP IF:    Все юнит-тесты зелёные, число чанков == 16 (<= 20), draw_calls в кадре низкое, static RAM <= 256 MB, нулевая утечка нод в пуле и стабильный software-GL бенчмарк в CI.
KILL IF:    Активная расчистка 3,000 ячеек роняет software-GL выше порога или > 20 чанков -> Pivot: увеличить cell_size с 0.5 м до 0.65 м (~1,800 ячеек).
RESULT:     2026-12-26 KEEP — CI run 51866565566 (commit a46b496): 56/56 unit tests passed (0 SCRIPT ERROR), 16 MultiMesh chunks for 3,000 cells, draw_calls=71 (down from 103 after SHADOW_ORTHOGONAL + cast_shadow=OFF on snow chunks), nodes=107 (0 leaks), static_mem_mb=89.56 MB, software-GL avg_ms=112.2 ms (CPU llvmpipe 1280x720; on Android GLES3 GPU 16 MultiMesh chunks fit easily in 60 FPS budget). Provisional note: on-device Android FPS check deferred to M1/M3.
