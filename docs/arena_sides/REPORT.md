# Scroll-mode Side Scenery Enrichment

範圍：只改卷軸模式（Scrolling layout）左右兩側場景。固定模式 `FixedArena` 無改；玩法、碰撞、camera、arena 闊度、scroll 速度、出生／離場線、UI、敵人全部無改。

## 新增內容

- **5 款 tile 側邊組合**（7 塊 tile 輪替），每塊 tile 每邊一個合併靜態 mesh（共 14 個），包含：
  - 外側破損石台階、依崖壁延伸的矮牆殘段、石甕、木箱、斷柱、樹根。
  - 5 類大型地標按左右交替分配：斷裂守護巨像、深淵巨獸肋骨拱、破損引水道／拱橋、鎖鏈祭壇、晶洞方尖碑。
- **低頻遠景視差層**：7 個遠景 node 以 0.22x 捲動，放置巨型深淵塔樓／遠古拱骨剪影與少量紫光窗，與原有 0.42x 山脊及 1.0x tile 形成三層景深。
- **發光與動態點綴**：
  - 3 個可擺動吊燈籠（暖橙光暈）、11 個可擺動旗幟。
  - 青綠／紫色水晶簇、符文、方尖碑光縫、祭壇／巨像光暈。
  - 左右各一個只覆蓋場邊的漂浮微粒 emitter（x 範圍保持在 lane 外）。
- 所有新裝飾與可玩範圍保持距離：測試量得最近新幾何 `|x| = 7.299`（lane 邊界 6.6、curb 6.68）。

## 改動檔案

- `scripts/combat/arena_builder.gd`
  - `_build_scroll_tile` 加入 `_add_scroll_side_scenery`。
  - `SCROLL_SIDE_VARIANTS = 5`，tile 使用 `i % 5`。
  - `_build_scroll_far_layer`、`_build_scroll_atmosphere`、`_add_scroll_side_extras`、批次 mesh helpers。
  - `advance_scroll` 加入遠景層 0.22x 捲動及獨立的 64.4u 環形 wrap。
  - `_process` 的 `_spin_nodes` 支援 `lantern` 擺動。
- `tools/qa_scroll_sides.gd`（新增）：截圖 QA，支援 `--baseline` 隱藏新增裝飾作 before 對照。
- `tools/test_scroll_sides.gd`（新增）：12 項 scroll-side 驗收測試。

## 未改動

- `FixedArena`／固定模式所有場景建構。
- `ScrollManager`、`StageDirector`、`combat_scene.gd`、`hud.gd`、physics／bounce bounds、spawn/despawn 設定。
- 原有 `_scroll_tiles` 7 塊、`_scroll_bg_tiles` 7 塊、`SCROLL_TILE_LEN = 9.2`、`SCROLL_POOL_SPAN = 64.4`、wrap 邊界、ScrollEnergyWall 零子節點。

## 驗收結果

- 新增 `test_scroll_sides.gd`：**12 / 12 PASS**
  - 7 tile pool、near parallax 7、far parallax 7、5 variants
  - 14 個 merged batch
  - 新幾何全部在 lane 外（min |x| 7.299）
  - 無 physics collision、無 FogCurtain、ScrollEnergyWall 仍無可視子節點
  - 遠景層 60 秒捲動 wrap 正常
  - lantern ≥1、banner ≥4、2 個側邊微粒 emitter
- 原有 12 套 + UI 測試：**1450 + 14 = 1464 PASS / 0 FAIL**
- 合共 **1476 PASS / 0 FAIL**
- `--headless --import`：exit 0、0 errors
- Windowed scroll smoke（240 frames）：exit 0、0 errors
- `qa_scroll_showcase.gd`：9 張、0 script errors
- `qa_scroll_perf.gd`（48 enemies + 8 obstacles + pickups）：穩定約 **7.49 ms/frame、133.5 FPS**（3 次 7.20–9.00 ms；改動前約 6.89 ms / 145 FPS）

## 截圖

- Before（同一 seed／tile 位置，`--baseline` 隱藏新增裝飾）：`docs/arena_sides/before/`
- After：`docs/arena_sides/after/`
  - `00`–`05_scroll_side_variant.png`：六次位移覆蓋 5 款側邊組合（HUD 隱藏）
  - `06_scroll_stage2_wider.png`、`07_scroll_stage3_widest.png`：1.2x／1.4x 場地闊度，HUD 顯示
- 正常遊戲 showcase：`docs/arena_sides/showcase/`
- 測試 logs：`docs/arena_sides/test_logs/`

未 commit、未 push。
