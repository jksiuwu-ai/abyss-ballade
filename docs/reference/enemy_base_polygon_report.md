# 敵人多邊形底座、瞄準預覽反彈、玩家體型 -30%（2026-12-25）

> **後續更新（2026-12-26）**：底座多邊形機制已搬入 `EnemyRig25D`（`scripts/combat/enemy_rig/enemy_rig.gd`），
> 11 個敵人全部換成獨立物種 2D 分層 Polygon2D rig；`enemy_poly_visual.gd` / `qa_enemy_poly.gd` 已刪除。
> 底座形狀、64 條反彈邊、數值完全不變。見 `docs/reference/enemy_rig_report.md`。

狀態：**已完成，未 commit**。所有 11 種敵人（9 種 regular + 2 種 mini-boss）都有獨一無二嘅凸多邊形底座，波會按底座真實邊法線反彈，瞄準預覽虛線亦會喺底座斜邊反彈；玩家視覺體型縮 30%，`catch_radius` 等玩法數值不變。

## 1. 底座形狀分配（全部唔同）

`base_size` 係底座包圍盒世界尺寸（寬 × 深）；全部 ≤ footprint 並 ≥ footprint 單軸 44%。`+Z` 為面向玩家方向（尖端／闊邊向前）。

| 敵人 | 底座形狀 | 邊數 | base_size (W×D 世界單位) | footprint 世界尺寸 |
|---|---|---|---|---|
| mireling | pentagon（盾形尖向前） | 5 | 1.50 × 1.20 | 1.89 × 1.89 |
| skitter | triangle（尖向前） | 3 | 1.00 × 1.02 | 1.17 × 1.17 |
| brute | octagon（寬扁八邊） | 8 | 2.50 × 1.55 | 3.77 × 1.89 |
| thorncast | diamond | 4 | 1.55 × 1.60 | 1.89 × 1.89 |
| gloamjelly | heptagon | 7 | 2.30 × 1.55 | 3.77 × 1.89 |
| motejelly | trapezoid（闊邊向前） | 4 | 0.92 × 0.88 | 1.09 × 1.09 |
| sporevent | nonagon | 9 | 3.40 × 1.55 | 5.66 × 1.89 |
| sporeling | hexagon | 6 | 1.05 × 1.05 | 1.23 × 1.23 |
| gravemaw（BOSS） | decagon | 10 | 5.20 × 3.60 | 11.31 × 5.66 |
| bog_tyrant（MINIBOSS） | rect | 4 | 3.20 × 2.00 | 5.66 × 3.77 |
| thorn_oracle（MINIBOSS） | kite | 4 | 3.60 × 2.30 | 7.54 × 3.77 |

總共 **64 條反彈邊**（舊版只係 4 個正交方向）。形狀資料由 `combat_data.gd` 的 `base_shape` / `base_size` 定義；舊有未使用嘅 legacy `hit_shape` / `hit_size` 欄位已由 `EnemyDefinition` 移除並改名承接。

## 2. 實作

### 幾何 / 資料
- `scripts/combat/hit_shape.gd`：
  - 新增 convex 形狀 `trapezoid / kite / pentagon / heptagon / nonagon / decagon`（連同原有 `rect / triangle / diamond / hexagon / octagon`）。
  - `local_polygon(kind, size)` 統一生產 **包圍盒 = `size`、置中、CCW、+Z 向前** 嘅凸多邊形；regular n-gon 用 `offset = PI/2 - PI/n` 令正面有一條平邊。`regular_polygon` 舊有 hexagon/octagon 行為已一般化，`SUPPORTED_KINDS` / `normalize_kind` / `shape_label` 同步更新。
  - 新增 `edge_normals(points)`。
  - 新增 `sweep_circle_vs_polygon(origin, direction, radius, polygon)`：swept circle vs convex polygon 精確解析（vertex disks + offset edge lines），回傳最早 `{t, normal, point}`；用於瞄準預覽。Fuzz 1760 條隨機射線對密集取樣 0 miss / 0 false / 0 timing diff。
- `scripts/combat/enemy_definition.gd`：`base_shape`（normalize，circle fallback rect）、`base_size`（Vector2 / Array / "w,h" 解析）。
- `scripts/combat/combat_data.gd`：9 種 regular + `MINIBOSS_DEFS` 2 種全部填入新 `base_shape` / `base_size`。
- `scripts/combat/enemy.gd`：
  - `_setup_base_polygon()` 在 `setup()` 計 `base_shape_kind`、`base_size`、`base_polygon_local`，並安全 clamp 落 footprint（`half - 0.02`）內；自訂 def 未提供時 fallback `rect` + footprint 62%。
  - `hit_half_extents`、lane clamp、grid 排位、分離、HUD bar 等全部照舊用 footprint → 佈局不變。
  - `_build_sprite_rig()` 建 `BasePolygon`（`EnemyBaseVisual`）做 enemy 直接子節點（唔跟 `ModelPivot` bob/pop）；pool / reactivate / die / hit flash / boss phase accent 全部有新 hooks。

### 底座視覺（`scripts/combat/enemy_base_visual.gd`）
- 以 `PixelArt.polygon_plate` / `polygon_ring` 建 3D 平面網格，外框**精確等於 `base_polygon_local` 碰撞多邊形**。
- 圖層（低 → 高 y）：
  - `BaseFill`（半透明底色盤，混合 `base_color`）
  - `BaseInset`（72% 內縮 plate）
  - `BaseInsetRing`（內縮 accent 細線）
  - `BaseOutline`（深色粗外框：half width `clamp(0.045×max_ext, 0.050, 0.100)`）
  - `BaseRim`（accent 發光外框，half width = 46% outline）
  - `BasePips`（單一 combined mesh：每個多邊形頂點一粒菱形亮點，6 個 MeshInstance3D / 底座）
- 全部 unshaded transparent StandardMaterial3D（render priority 1–6），cast_shadow off；y = 0.041…0.050（shadow 0.035、telegraph ring 0.06 之間）。
- 動態：`update_visual(t, windup_w, flash, spawn_w)` 脈動 accent、windup 加亮、受擊閃白、spawn 82%→100% 橫向 pop（只 scale XZ，Y 不變）；`set_accent()` 比 boss 相位色；`set_flash()` 即時受擊白閃；`reset_state()`。

### 波碰撞（`scripts/combat/ball.gd`）
- `_step_motion()` 敵人碰撞由 `HitShape.circle_vs_rect(pos2 - ep, collision_radius, e.hit_half_extents)` 改為 `HitShape.circle_vs_polygon(pos2 - ep, collision_radius, e.base_polygon_local)`（只有 polygon 為空才 fallback rect）。
- 反彈公式、法線方向約定、sub-step、cooldown、pierce/consume、事件 payload 全部不變；斜邊／尖角自然改變反彈角度，footprint 四個角落唔再無形反彈。

### 瞄準預覽（`scripts/combat/ball_pool.gd` + `scripts/combat/hud.gd`）
- `build_aim_preview(origin, dir, radius, max_bounces)` 現在同時掃描所有存活敵人嘅 `base_polygon_local`（`sweep_circle_vs_polygon`），同牆反彈一齊揀最早碰撞，逐段反射；忽略 `is_dead` 敵人；冇敵人時行為與舊版一致。
- `hud.gd::_draw_aim_preview()` 現在畫多段虛線：第一段維持金黃 0.95 alpha，反彈後續段 0.52 alpha（最多畫 4 段），反彈點照舊菱形 rune 標記 → 玩家睇到虛線打中敵人底座斜邊後偏折方向。
- 註：預覽用固定 `AIM_PREVIEW_RADIUS = 0.36` 近似波半徑；障礙物仍未納入預覽（維持舊行為）。

### 玩家體型 -30%（`scripts/combat/player.gd`，純視覺）
- `PLAYER_VISUAL_SCALE := 0.70`。
- `CUTOUT_WORLD_HEIGHT := 3.90 * 0.70 = 2.73` → 預設 2.5D Rigby2D billboard 同 v2 cutout 都按比例縮；`pixel_size` 由 `CUTOUT_WORLD_HEIGHT / 448` 得出，腳底 offset 236px 不變。
- `BASE_PIVOT_SCALE := 1.08 * 0.70 = 0.756` → 所有 `_pivot` 下 3D 模型（Blender Vesper 3D、程序 Vesper 3D、legacy warden）統一縮 30%；`VESPER3D_SCALE` 保持 1.032 相對值。
- 地面影同步縮：`_cutout_shadow` quad `2.35 → 1.645`；程序 3D blob shadow `2.9 → 2.03`；燈籠／法杖光 anchor ×0.70；跑步塵埃偏移 ×0.70。
- **不變**：`catch_radius = 1.32`、`STAT_BASE_CATCH_RADIUS`、`sync_stats()`、catch ring 大小、`get_aim_origin()`、移動速度、NOVA 範圍。玩家只係外觀細咗，玩法碰撞／接波範圍不變。

## 3. 測試 / QA

### 新 gates
- `tools/test_enemy_base_polygon.gd` → **32 pass / 0 fail**：
  - 11 形狀 bbox/置中/CCW/凸性/頂點數/唯一法線；每條邊 `circle_vs_polygon` 接觸+分離、`sweep_circle_vs_polygon` 入射 t/normal/起點重疊；`ensure_ccw`。
  - 11 敵人 `base_shape` 符合上表、全部唔同、尺寸 fit footprint。
  - runtime `BasePolygon`：`BaseFill` 頂點 = 碰撞多邊形頂點、`BaseOutline` 6×N 頂點、`BasePips` 6×N 頂點（6 個 mesh / 底座）、父節點 = enemy；windup/flash/accent/boss phase/spawn pop/pool reset+reactivate/death hide。
  - 真實波對全部 11 種 × 64 條邊逐邊反彈：單次命中、normal dot > 0.98、扣血、唔重複命中／唔黐住；高速 36u/s 唔穿透 triangle apex；mireling footprint 角落由舊 rect 可中變成 polygon 穿透。
  - 瞄準預覽：正面邊反射 +Z、斜邊反射法線方向、dead 敵人忽略、冇敵人時牆反彈不變。
- `tools/test_player_visual_scale.gd` → **24 pass / 0 fail**：常數比例、2.5D rig / legacy cutout pixel_size（2.73/448）、shadow 1.645、3D pivot 0.756 × group 1.032 = 舊 effective × 0.70、light anchor ×0.70、`catch_radius` 1.32 三模式不變、aim origin 不變、reset 保持 0.756。

### 更新既有測試 / QA
- `tools/test_scroll_mode.gd` 第 19 節：原本「4 條 footprint 邊」改為 `mireling`(pentagon 5 邊) + `brute`(octagon 8 邊) 全部多邊形邊反彈（13 條邊），保留 no-double/stick。
- `tools/test_enemy_poly_visual.gd`：加 `base_polygon_ground_visual_matches_collision` → 65/0。
- `tools/qa_phasef_bounce.gd`：改為 11 種 × 64 邊全部列印 → `PHASEF_BOUNCE_RESULT pass=64 fail=0`。
- `tools/qa_stage_flow.gd`：硬編 `1.08` 改為 `_player.BASE_PIVOT_SCALE`。

### 全套 Gates（headless）
全部通過：`test_scroll_mode` 306/0（期間另一條並行 draft UI 改版一度令 baseline JSON `draft_card_0` 未同步而 305/1；對方更新 `ui_layout_baseline.json` 後回復 306/0，同本次改動無關）。
- test_arena_bounds 30/0、test_combat_hud_layout 46/0、test_cutout_2d 323/0、test_enemy_base_polygon 32/0、test_enemy_no_knockback 22/0、test_enemy_poly_visual 65/0、test_phase1 46/0、test_phase2 166/0、test_phase3 137/0、test_phase4 130/0、test_phase5 219/0、test_player_rig25d 58/0、test_player_visual_scale 24/0、test_rig25d 92/0、test_rigby25d 103/0、test_scroll_inworld_expansion 28/0、test_scroll_sides 16/0、test_speed_controls 60/0、test_stage_director 130/0、test_telephoto_camera 12/0、test_ui_skin 14/0、test_vesper3d 243/0、test_vesper_facing 114/0、test_web25d 53/0、test_web_joystick 82/0、test_scroll_mode 306/0。

### Rendered QA（`docs/renders/demon_girl/enemy_base/`）
- `sheet_base_shapes.png`：11 種底座特寫 annotated sheet（kind / shape / 世界尺寸）。
- `sheet_ingame.png`：2×2 實機總表（regular lineup、aim preview facet bounce、玩家縮細後與敵人並排、GRAVEMAW decagon base）。
- 逐張：`01_regular_lineup.png`、`02_bog_tyrant_rect_base.png`、`03_thorn_oracle_kite_base.png`、`04_gravemaw_decagon_base.png`、`05_aim_preview_base_bounce.png`、`06_smaller_player_with_enemies.png`、`07_base_shapes_topdown.png`。
- 重現：
  ```powershell
  godot --path . --resolution 1280x720 --script res://tools/qa_enemy_base.gd -- <out_dir>
  # 另會輸出 cell_<kind>.png（各底座 420x320 特寫）供合成 annotated sheet
  ```

## 4. 已知限制 / 可調
- 底座形狀全部 convex；未有 concave 形狀（需要 convex decomposition）。
- 玩家體型改動只影響視覺；如日後想再改 `catch_radius` 可另開一個 gameplay 平衡決定。
- 預覽以 0.36 半徑近似所有波（大波實際半徑更闊）；預覽仍然唔計障礙物。
