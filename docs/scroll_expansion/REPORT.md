# 卷軸模式戰場原地擴闊（相機固定、場邊外移）

## 目標

參考片段入面戰場擴大嘅效果：**角色、敵人、HUD 比例不變，左右牆同場景向外移開，露出更多地面**。唔再靠鏡頭拉遠／zoom out。

- 只改**卷軸模式（scroll，正常預設）**。
- 固定模式（fixed，legacy）保留原本 `arena.scale.x` ＋ 鏡頭 zoom 行為。
- 最終 Boss 壓力效果（相機輕微拉遠少少＋傾斜）屬獨立機制，保留。

## 做法

### 1. 鏡頭全程固定（卷軸模式）

- 沿用現有 30° mild telephoto 透視鏡頭，pitch `-52.3°`。
- Stage 1／2／3 期間 `camera.position = (0, 34.52269, 21.92063)`、rotation、FOV `30°` 完全不變。
- `apply_arena_framing()` 喺卷軸模式忽略 `zoom`，強制 `_set_camera_zoom_target(1.0)`、`arena.scale = Vector3.ONE`。
- 擴闊開始／完成時，卷軸模式唔再觸發鏡頭震動（`add_shake` 只保留俾固定 legacy）。
- 固定模式維持舊有 `camera_zooms = [1.0, 1.22, 1.30]` ＋ `arena.scale.x` framing。

### 2. 左右場邊真正向外移

每個卷軸 tile 拆成 `ScrollSide_L`／`ScrollSide_R` 兩個 pivot group：

- 路緣石、符文刻度、apron、矮牆、平台、崖壁、地標、水晶、光暈、banner、燈籠、brazier、pillar、碎石、局部光源全部跟 pivot 移。
- `set_scroll_lane_half_width(half_w)` 只改 pivot `x`：
  - `delta = half_w - 6.6`
  - 左 pivot `x = -delta`；右 pivot `x = +delta`
  - 冇任何 `scale` 改動，所以場景物件保持原本大小同形狀。

| 階段 | 半闊 | 每側外移 | 遠景層外移（55%） |
|---|---:|---:|---:|
| Stage 1 | 6.60u | 0.00u | 0.00u |
| Stage 2 | 7.92u | 1.32u | 0.726u |
| Stage 3 | 9.24u | 2.64u | 1.452u |

- 遠景 citadel 層per flank加咗 `FarFlank_L/R` pivot，跟 55% 距離外移，保持景深同避免被外崖遮住。

### 3. 中間露出新地面

- 每塊 tile 加咗固定嘅左右 `FloorWingL/R` 延伸地板，由 `x = ±6.8` 起，闊 2.95u（覆蓋最大外移至 ±9.75）。
- UV 用世界座標（`x / TILE_PERIOD`、`z / TILE_PERIOD`），同原本 `LaneFloor` 嘅紋理完全連續，冇拉伸。
- 基礎闊度時延伸地板藏喺 apron／崖壁下面；場邊外移時逐步露出。
- apron 輕微抬高到 `y = -0.0015`（延伸地板 `y = -0.0045`），避免重疊閃爍。

### 4. 擴闊節奏

沿用現有 pre-boss warning：

- warning 開始即啟動擴闊，2.0 秒內以 smoothstep 完成，Boss 喺 warning 結束（2.2 秒）後先出現。
- Warning 期間卷軸照常前進，唔鎖場、唔清 obstacle、唔出 gate seal。
- 擊敗 Boss 後只做反應爐掉落／短暫 respire，唔再二度擴闊。
- 完成時保留原本 `arena_expand_fx()` 場邊 ring／glow；卷軸模式唔加鏡頭震動。

### 5. 玩法邊界同步

- `lane_half_width`、`ScrollManager.lane_width`、玩家左右界限、敵人 formation 側牆界限全部跟新闊度（6.6 → 7.92 → 9.24）。
- 上下 Z 範圍、螢幕頂部 boundary、生成線、離場線、tile pool 垂直覆蓋、玩家 Z bounds、sphere／aim projection **完全唔變**。
- Stage 1／2／3 期間 fixed camera 嘅 ground window 固定為 `top=-23.3969`、`bottom=7.4795`。
- F7 按鍵切換：scroll → fixed 還原 legacy x-scale ＋ 對應 stage zoom；fixed → scroll 還原 `arena.scale = 1`、pivot 位移同固定鏡頭。
- F3／F5 debug 跳段會 snap 到正確新闊度（pivot 位移）同固定鏡頭。

## 改動檔案

- `scripts/combat/arena_builder.gd`
  - 卷軸側景 pivot、`set_scroll_lane_half_width()`、`FloorWingL/R`、遠景層 pivot。
- `scripts/combat/combat_scene.gd`
  - 卷軸模式 `apply_arena_framing()`／`set_layout_mode()`／`_apply_layout_for_run()` 分流，固定鏡頭＋in-world width。
- `scripts/combat/stage_director.gd`
  - 卷軸模式 pre-boss 擴闊唔加鏡頭震動；fixed legacy 維持原狀。
- `scripts/combat/combat_data.gd`
  - 只更新 `camera_zooms` 註解（明確標示 legacy fixed 用）。
- `tools/test_scroll_mode.gd`
  - 更新 scroll 擴闊／ground window／player bounds／pre-boss 測試至「固定鏡頭＋場邊外移」新契約。
- `tools/test_scroll_sides.gd`
  - 配合 pivot 結構更新查詢路徑；外側裝飾檢查改為 playable lane 以外，merged batch／far layer 需越過 inner cliff foot。
- `tools/test_scroll_inworld_expansion.gd`（新增，28 checks）
- `tools/qa_scroll_expansion.gd`（新增，windowed 9 張截圖 QA）

## 驗證

### 自動測試（全部 headless）

- **19 / 19 套 `tools/test_*.gd`：2,124 pass、0 fail、0 script error**
- 重點 suites：
  - `test_scroll_inworld_expansion`：**28 / 28**
  - `test_scroll_mode`：**306 / 306**
  - `test_scroll_sides`：**16 / 16**
  - `test_stage_director`：**130 / 130**
  - `test_telephoto_camera`：**12 / 12**
  - `test_phase3`：**137 / 137**
  - 其餘 13 套全部通過：phase1 46、phase2 166、phase4 130、phase5 219、arena_bounds 30、combat_hud_layout 46、speed_controls 60、web_joystick 82、vesper_facing 114、ui_skin 14、cutout_2d 323、vesper3d 243、enemy_no_knockback 22。

### 匯入／Smoke／效能

- `--headless --import`：exit 0、0 errors
- Windowed smoke（1280×720、`--character=wanderer`、240 frames）：exit 0、0 errors
- `qa_scroll_perf.gd`：**6.98 ms/frame、143.2 FPS**（48 enemies、8 obstacles、12 gold、48 shards、14 heals）

### Windowed Render QA

- `qa_scroll_expansion.gd`：9 張截圖、0 errors
  - `EXPANSION_QA_RESULT cam_fixed=true ground_fixed=true`
  - 每個 snapshot（base、t=0.0／0.5／1.0／1.5／2.05、Stage 2／3）鏡頭位置、rotation、FOV、ground top/bottom 全部固定：
    - `pos=(0.0, 34.52269, 21.92063)`、`fov=30.00`
    - `top=-23.397`、`bottom=7.479`
  - 擴闊進度：
    - t=0.00：mult 1.000、lane 6.600、pivotR 0.000
    - t=0.50：mult 1.031、lane 6.806、pivotR 0.206
    - t=1.00：mult 1.100、lane 7.260、pivotR 0.660
    - t=1.50：mult 1.169、lane 7.714、pivotR 1.114
    - t=2.05：mult 1.200、lane 7.920、pivotR 1.320（完整 Stage 2 闊度）
    - Stage 3：lane 9.240、pivotR 2.640
- `qa_scroll_showcase.gd`：9 張截圖、0 errors（natural scroll、obstacles、pre-boss warning、mini-boss、final boss＋pressure、respite reactor、debug overlay、F7 fixed、back to scroll）
- `qa_march_showcase.gd`：10 張 `MARCH_SNAP`、0 errors（fixed legacy regression）

## 截圖

- Before（舊：Stage 2 鏡頭拉遠、成個畫面縮細）：`before_stage2_zoomout_camera.png`
- After 擴闊逐格（HUD 隱藏方便睇場邊）：`after/00_base_clean.png` 至 `after/08_stage3_widened_hud.png`
  - `00_base_clean.png`：Stage 1 基礎闊度
  - `01_expand_t0_0.png` → `05_expand_t2_05_complete.png`：0／0.5／1.0／1.5／2.05 秒
  - `06_stage2_widened_clean.png`：Stage 2 完整闊度
  - `07_stage3_widened_clean.png`、`08_stage3_widened_hud.png`：Stage 3 最大闊度
- After 實際 HUD／戰鬥 showcase：`showcase/03_preboss_warning_widening.png`、`showcase/04_miniboss_scrolling.png`、`showcase/05_final_boss_scrolling.png`
- Logs：`logs/`

## 狀態

未 commit、未 push。工作區有其他並行 worker 嘅未追蹤檔案（`tools/rig25d/`、`docs/renders/demon_girl/rig25d/`、`tools/blender/vesper3d/__pycache__/`），今次冇觸碰。
