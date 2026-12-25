# 怪物移速 −20%、3D 場景多邊形／像素 +50%、移除 Boss 壓力發光線（2026-12-26）

狀態：已完成（未 commit；上一版 `9dc064d` 之後的改動）。

## 1. 怪物移動速度 −20%
- `scripts/combat/enemy.gd` 新增 `const ENEMY_SPEED_SCALE := 0.80`，`setup()` 計 `speed = definition.speed * opts.speed_mult * ENEMY_SPEED_SCALE`。
- 覆蓋所有 regular／elite／affix／miniboss／final boss／summon／split／scroll-march 敵人；`opts.speed_mult`（segment、elite、frenzied 等）照常疊乘。
- 不變：`definition.speed` 原始數據（mireling 1.12 等）、玩家速度／catch radius、波速、敵人投射物、攻擊間隔、Boss 壓力線推進 `boss_push_speed` / `boss_track_speed`、scroll 世界捲動速度。
- 更新測試：`test_scroll_mode` march 期望改用 `enemy.speed`；`test_stage_director`、`test_phase3` 期望 ×0.8。

## 2. 3D 場景多邊形 +50%（ArrayMesh 靜態三角面實測）
| 場景 | 之前 | 之後 | 比例 |
|---|---|---|---|
| FixedArena（可見 ArrayMesh tris） | 6,504 | 10,292 | ×1.58 (+58%) |
| Scroll arena（排除隱藏 FixedArena） | 87,142 | 141,546 | ×1.62 (+62%) |
| Gate seal | 1,540 | 3,068 | ×1.99 |

- `scripts/combat/arena_kit.gd`：
  - `chamfered_box`：每面加 raised inner panel + 4 條斜邊飾條 → 44 tris → 92 tris（`panel_detail=false` 可關，用於遠景）。
  - `prism`：≥5 邊自動 ×1.5 邊數（10→15、8→12、6→9…）；4 邊（方柱／屋頂）不變；遠景可 `auto_detail=false`。
  - `crystal`：邊數 ×1.5（6→9）；`column`：10/12 邊柱身 ×1.5、柱身分成兩段鼓身、破柱碎片 4→6；`arch_yz` segs ×1.5。
  - `roof`：每層加 4 個飛簷椽尾 + 4 個斗拱墊塊（`detail_rafters=false` 用於遠景）。
  - `cliff_facade`：rows / cols ×1.5（4×8 → 6×12）；`floor_inlays`：邊帶、中心徽章（3→5）、符文虛線、板縫（4→7）、角花／小飾釘全面提升。
  - `far_citadel`：使用 lighter detail 保持遠景成本（prism/roof/chamfer 關閉高細節），Far 層 58k→37k tris，全場同時由 162k 降到 141.5k。
- 保持：7 tiles、pivots 7+7、far 7+7、bg 7、FloorWing、lane 淨空、wrap edges、碰撞／footprint 全部不變；新增幾何仍然合併於既有批次／mesh，MeshInstance 數維持 1245。

## 3. 3D 場景像素 +50%（線性 ×1.5＝總像素 ×2.25）
- `scripts/combat/pixel_art.gd` 全部程序生成貼圖重新以 1.5× 線性解析度繪製（非模糊放大；UV repeat / 世界 tile 大小不變）：
  - floor / floor_center / rock 32→48、stone / speckle 16→24、glow_soft 32→48、spark 8→12、ring 64→96、shadow 32→48、crack 64→96、flame 16→24、orb 16→24、banner 16×24→24×36、placeholder 8→12。
- `project.godot`：`rendering/scaling_3d/scale=1.5` → 3D 場景以 1920×1080（×1.5 線性，總像素 ×2.25）渲染再縮到視窗；HUD／Canvas 維持 1280×720 邏輯座標（UI baseline / layout 測試不變）。
- 範圍只限 3D 場景／環境；依確認唔改玩家／敵人 2D/2.5D SubViewport 解析度或角色多邊形數。

## 4. 移除大 Boss 身前發光線條
- `scripts/combat/combat_scene.gd`：`_ensure_pressure_line()` 不再建立 `PressureCore` box 或 `PressureGlow` quad；`_pressure_core_mat` / `_pressure_glow_mat` 已刪除。
- `PressureFront` 只保留為**不可見 logical marker**（`visible=false`、0 子節點），`set_pressure_line()` 繼續記錄 z/width 供 StageDirector 狀態與舊測試檢查；`_update_pressure_visual()` 只累加時間，不再改任何材質。
- StageDirector 壓力機制、傷害、玩家 Z 限制、相機 pressure tilt/zoom 全部不變；只係視覺上唔再有紅光線。

## 5. 測試 / QA
- 新 gate `tools/test_scale_and_boss_line.gd` → **23/0**：ENEMY_SPEED_SCALE=0.8、11 種敵人速度 = 定義×0.8、speed_mult 疊乘、原始資料不變、玩家／波／push 不變；fixed/scroll 三角面 ≥ +50% 且 mesh 數唔膨脹；全部 PixelArt 貼圖尺寸、placeholder 12²、3D scale 1.5、canvas 1280×720；pressure line 零 MeshInstance / 零材質 / 加 pressure 後 effects mesh 數不變。
- 全套 32 個 headless gates 全部 pass（GATES_PASS=32, GATES_FAIL=0），包括更新後的 test_scene_atmosphere 40/0、test_scroll_mode 306/0、test_scroll_sides 16/0、test_stage_director 130/0、test_phase3 137/0、test_scale_and_boss_line 23/0。
- QA `docs/renders/scene_redesign/` 已重新截圖（1.5× 貼圖＋新細節＋3D 1.5× 像素）；sheets 已重建：`sheet_overview.png`、`sheet_scroll_variants_dawn.png`、`sheet_timeline_dawn_to_abyss.png`。
