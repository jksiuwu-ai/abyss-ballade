# 地板去像素化 → 日系動畫背景美術（Anime Floor）

> **已於 2026-12-26 被取代**：用戶之後決定環境改為**寫實 PBR 環境**（CC0 ambientCG 材質），
> `anime_floor.gdshader` / `anime_inlay.gdshader` 已刪除，改由 `shaders/pbr_floor.gdshader`、
> `shaders/pbr_inlay.gdshader` 取代；見 `docs/reference/pbr_scene_report.md`。以下保留作為歷史記錄。
> 當時已確認移除嘅 lane 邊金線／色帶／飾板、黑橫線、裂紋等亦唔會再出現（`floor_inlays` 只剩中央 runner 馬賽克）。

日期：2026-12-26。狀態：已完成，未 commit。

## 目標 / 確認
- 取消地板的 pixel 風格，改為日系動畫背景美術（賽璐璐手繪石板＋乾淨線稿＋光澤）。
- 範圍：lane floor、center runner、apron floor、floor wings、fixed arena floor、under-plane，以及平台頂面（inner / outer terrace tops）。牆身、崖壁、道具維持原狀。
- 保留 FloorInlays 3D 浮雕幾何（改平滑動漫琺瑯／金屬材質）。

## 實作
### 新 shader `shaders/anime_floor.gdshader`（spatial，零 texture）
- 花紋用 model-local XZ（tile-local）：跟住 scroll tile 一齊移動，7 tiles 之間 seamless（每 9.2u 對齊 period）；floor wings 同 lane 用同一座標系。
- Modes：
  - `0` lane / wing：錯縫大石板 running bond、每塊 3-tone 賽璐璐明暗面、內側 bevel 高光、grout＋深色 ink 溝縫、偶爾裂紋、低頻手繪色斑、外側苔蘚。（2026-12-26 後續：已移除原本喺 runner 兩側嘅金黃色 pinstripes／菱形飾釘，以及 runner 外圈金色 border 線，見下面「黃色直線移除」。）
  - `1` center runner：深色拋光漆面、寬向色帶、中央 sheen、每 4.6u 大菱形徽章（金圈＋主題色圈＋中心寶石），高光澤 roughness 0.34–0.58；只保留一條極細嘅主題 accent 色內側 trim（非黃色），原本嘅金黃色 border 線已移除。
  - `2` apron：較細、較淡嘅石板＋苔蘚。
  - `4` terrace tops：更大嘅石板＋moss cushions＋小葉點。
  - `5` deep under-plane：深色平面。
- Uniforms：7 套 `FLOOR_THEMES` palette（base / light / shadow / seam / inlay / accent / moss / runner_base / runner_light / runner_shadow / gloss），`night_mix` 由 `ArenaBuilder.set_time_of_day()` 傳入（RunAtmosphere depth）。
- 完全冇 sampler2D / pixel texture / nearest filter；fwidth anti-alias 保持乾淨線稿。

### 新 shader `shaders/anime_inlay.gdshader`
- FloorInlays / FixedFloorInlays 浮雕用 vertex colour（無貼圖）＋柔和 cel lift、金屬感 gloss、少量 emission；`FloorInlays` 幾何完全保留（多邊形數量不變）。

### `scripts/combat/arena_builder.gd`
- 所有地板材質由 `PixelArt.material("floor")` 改為 `ShaderMaterial`：
  - Fixed：`_floor_mat`(mode 0, theme 5)、`_floor_center_mat`(1)、`_apron_mat`(2)、`_under_mat`(5)。
  - Scroll：7 套 theme × (floor 0 / runner 1 / apron 2 / terrace 4)，`_theme_floor_mats` / `_theme_runner_mats` / `_theme_apron_mats` / `_theme_terrace_mats`，7 個 tile variant 各自用自己 theme。
  - `_scroll_floor_trim_mat` / `_fixed_floor_trim_mat` → `anime_inlay` shader。
- 新 `_add_scroll_terrace_tops()`：每個 flank 喺 inner shelf top y=1.304、outer shelf top y=2.204 加 `TerraceTops` 平面（SurfaceTool、UV 無關、模式 0/4），遮住原本 pixel rock 頂面；14 個 nodes（7 tiles × 2）。
- `FLOOR_THEMES` 7 套動漫色盤放 `scripts/combat/arena_kit.gd`；`floor_inlays()` 改用 floor palette 嘅金／accent／seam／runner 色，避免大白塊。
- 保留所有 node 名（`LaneFloor`、`CenterRunner`、`FloorWingL/R`、`ApronFloor`、`FloorInlays`、`FixedFloorInlays`）、mesh 尺寸、y 高度、tile/pivot/wrap/lane 佈局、碰撞、footprint。
- PixelArt 嘅 `floor` / `floor_center` generator 保留但唔再被 3D 地板使用。

## 測試 / QA
- 新 gate `tools/test_anime_floor.gd` → **19/0**：
  - floor / inlay shader 冇 sampler / texture sampling。
  - 7 tiles 全部 floor surfaces（LaneFloor×7、CenterRunner×7、FloorWing×14、ApronFloor×14 = 42）+ FloorInlays×7 + TerraceTops×14 全部用 `anime_floor` / `anime_inlay` shader，mode 正確。
  - FloorInlays 幾何仍存在；LaneFloor 13.6×9.2、Runner 3.16×9.2、fixed 13.6×32 唔變。
  - 7 套 palette 全部唔同、7 套 material sets、7 個 tile 實際用到 7 個 palette。
  - Fixed arena LaneFloor / CenterRunner / ApronL/R / UnderPlane / FixedFloorInlays 全部用 anime shader。
  - `set_time_of_day(0.65)` → 所有動漫 floor / inlay materials 的 `night_mix` 同步 0.65。
- 全套 **33 個 headless gates 全部 pass**（GATES_PASS=33, GATES_FAIL=0）。
- QA（`tools/qa_scene_redesign.gd` 輸出到 `docs/renders/anime_floor/`）：
  - `sheet_anime_floor_overview.png`、`sheet_anime_floor_variants.png`、`compare_pixel_vs_anime_floor.png`（before pixel floor vs after anime floor）。
  - 15 張：7 variants、fixed arena、timeline t=0..540s、abyss gameplay＋HUD。
- 實機睇過：日間係粉彩手繪石板＋金線＋紅／藍 runner；黃昏玫瑰色；夜晚深藍＋冷光 glint，波、敵人底座圈、瞄準虛線仍然清楚。

## 黃色直線移除（2026-12-26 後續）
- 用戶要求「移除戰場中間的幾條黃色直線」。
- 只改 `shaders/anime_floor.gdshader`，未改任何幾何／節點／材質分配：
  - lane mode（`floor_mode=0`）：移除 `stripe1`（|x|=2.16）、`stripe2`（|x|=2.28）、`stripe3`（|x|=5.90）三組連續金色 pinstripes，連帶移除沿內側金線嘅金色菱形飾釘 `stud`；lane 發光只剩石板本身嘅微弱 ambient emission。
  - runner mode（`floor_mode=1`）：移除 `line1` 金色 border 線（|x|≈1.47）；保留極細嘅主題 `accent_col` trim（`line2`）同 cel edge shadow。
- 平台頂面、apron、fixed arena（同一 shader）亦不再有黃色直線。
- FloorInlays 3D 浮雕幾何完全不變（lane 外緣 x=±6.22 嘅 3D 金色條屬原本確認要保留嘅浮雕，唔屬「戰場中間」直線）。
- 重出 QA：`docs/renders/anime_floor/` 15 張 + 3 張 sheet（`compare_pixel_vs_anime_floor.png` 已用新圖重造）。
- 重跑 gates：`test_anime_floor` 19/0、`test_scene_atmosphere` 40/0、`test_scale_and_boss_line` 23/0、`test_scroll_mode` 306/0 全過。

## 黑色橫線／兩側藍紅直線移除（2026-12-26 後續 2）
- 用戶要求「移除地板的黑色橫線和兩側的藍色紅色直線」。
- `shaders/anime_floor.gdshader`（runner mode）：移除剩低嘅 `line2` 主題 accent 色 border 線（|x|≈1.36）同 runner 兩側小金色 star-dots；runner 而家只有 cel 色帶、中央 sheen、edge shadow 同菱形徽章鏈，完全冇直線邊框。
- `scripts/combat/arena_kit.gd` `floor_inlays()`（scroll 7 tiles 同 FixedFloorInlays 共用）：
  - 移除 7 條橫跨全 lane 嘅深色石板縫 box（`Vector3(12.3, 0.012, 0.05)`，即係「黑色橫線」）。
  - 移除 lane 兩側 x=±6.08 嘅連續 `rune` accent 色線（藍／青／紅／粉隨主題，即係「兩側藍色紅色直線」）。
  - 移除 runner 兩側 x=±1.42／1.56 嘅短虛線 seam（rune＋gold 色）。
  - 保留：lane 外緣深色帶（±6.36）、金色浮雕條（±6.22）、border 菱形板（±5.92）、runner 中央菱形馬賽克＋十字飾條、四角楔形板。`FloorInlays` / `FixedFloorInlays` node 同其餘浮雕幾何不變。
- 重出 QA `docs/renders/anime_floor/`（15 張 + 3 張 sheet）。
- Gates：`test_anime_floor` 19/0、`test_scene_atmosphere` 40/0、`test_scale_and_boss_line` 23/0（三角面 baselines 仍然達標）、`test_scroll_mode` 306/0、`test_scroll_sides` 16/0、`test_scroll_inworld_expansion` 28/0、`test_arena_bounds` 30/0。

## 紅圈裝飾移除（2026-12-26 後續 3，按截圖）
- 用戶截圖紅圈位置 = lane 邊嘅小方塊／三角形 3D 浮雕 + 邊線發光 T 形標記。
- `scripts/combat/arena_kit.gd` `floor_inlays()`：移除剩低嘅 lane 邊裝飾幾何：
  - border 菱形飾板（x=±5.92，5 個／tile）
  - 四角楔形三角板（x=±5.55）
  - 小菱形飾釘（x=±5.28）
  - `FloorInlays` 而家只剩 lane 外緣深色帶（±6.36）、金色浮雕條（±6.22）同中央 runner 菱形馬賽克＋十字飾條。
- `scripts/combat/arena_builder.gd`：
  - 移除 `RuneTick` / `RuneTickNub`（scroll 每 tile 每邊 4 個、fixed 由 `_build_lane_trim()` 生成）——就係紅圈入面青／金色 T 形發光標記。`_build_lane_trim()` 已整條刪除。
  - 移除 fixed arena 遺留嘅 `RunnerTrim` 金色直線（x=±1.61，scroll 之前已刪）。
  - 為維持固定場景 ≥ baseline ×1.5 多邊形，fixed arena 嘅 `CurbBlock`（16 個）改為 chamfered ArrayMesh（44 tris／個，`_rock_mat`），node 名不變。
- 實測三角形：fixed = 10,328（ratio 1.59）、scroll visible = 136,926（ratio 1.57）、gate = 3,068，全部 ≥ 1.5× baseline。
- 重出 QA `docs/renders/anime_floor/`；全套 **33 gates pass**。

## lane 邊線與石板裂紋移除 + 全地圖同類檢查（2026-12-26 後續 4，按截圖）
- 用戶截圖大紅圈 = lane 邊剩低嘅 FloorInlays lane-side bands（深色帶 ±6.36 + 金／主題色 trim bar ±6.22，Crystal Grotto 主題會變青色）；小紅圈 = shader 畫喺石板入面嘅裂紋（crack）。
- `scripts/combat/arena_kit.gd` `floor_inlays()`：整段 lane-side colour bands 移除。`FloorInlays` / `FixedFloorInlays` 而家只剩中央 runner 菱形馬賽克（菱形寶石 + 十字飾條）。
- `shaders/anime_floor.gdshader` `slab_layer()`：移除 painted crack block（lane / wing / apron / terrace / fixed 全部 mode 共用，一次清晒）。
- **全地圖同類審計**（scroll 7 個 variant、fixed arena、apron、terrace tops、under-plane、shader 5 個 mode、arena_builder 所有 floor/trim/tick/seam node）：
  - 已冇任何 lane 邊 trim bar／色帶、長直線、發光 tick、黑橫線、邊框飾板、虛線 seam。
  - 剩下嘅線狀物：石板磚縫（anime 地板本体，保留）、每塊石板內側 bevel 高光（保留）、中央徽章菱形環同十字飾條（保留，屬徽章圖案）、HUD 瞄準虛線（遊戲 UI，非地板）、出生點印記 / 敵人底座圈 / 攻擊 telegraph（遊戲標示，保留）。
- 三角面：fixed 10,280（ratio 1.58）、scroll visible 136,590（ratio 1.57）、gate 3,068，全部 ≥ 1.5× baseline。
- QA `docs/renders/anime_floor/` 已重出（15 張 + 3 sheets）；全套 33 gates 全過。

## 已知可調
- 日光最亮時地板偏粉彩、石板对比較柔和；如想更濃烈可以再校 `FLOOR_THEMES` base / light 或 shader cel light ratio。
- 7 個 tile 用 7 個唔同 palette，所以相鄰 tile 有明顯色盤交界；如想淡化交界可以之後做 tile 邊界 mix。
- 場景其他物件（崖壁、道具、水晶）仍然用 pixel texture；今次確認只改地板／平台頂面。
