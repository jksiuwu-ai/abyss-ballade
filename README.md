# ABYSS BALLADE — 2.5D 反彈波 Roguelite Prototype

Godot 4.8、100% GDScript、Compatibility renderer。原創 low-poly 3D 美術 + 程式生成 pixel 貼圖；
**目前進度：Phase 1（核心操作、瞄準、波池同波循環）**，原有 Boss 波 / Nova / 結算等臨時內容沿用自舊 prototype，Phase 2–5 未開始。

## 立即試玩（Web / Phase 1）

### **https://jksiuwu-ai.github.io/abyss-ballade/**

> 已更新到 Phase 1 build（`main` commit `094a609` 匯出，部署喺 `gh-pages` commit `d797b35`）。用桌面或手機瀏覽器（WebGL 2）打開即可；詳細操作見下面。  
> 原始碼：https://github.com/jksiuwu-ai/abyss-ballade

![Combat](docs/preview_combat.png)

## 執行

- 用 Godot 4.8 開啟 `project.godot`（主場景 `res://scenes/combat/combat_scene.tscn`）
- 或：`Godot_v4.8-stable_win64.exe --path .`

### 操作

| 輸入 | 功能 |
| --- | --- |
| `W A S D` / 方向鍵 / 手掣左搖桿 / Web 左下虛擬操控桿 | 喺下方戰鬥區自由 2D 移動（X = 通道左右，Z = 1.2–5.0） |
| 滑鼠 / 手掣右搖桿 | 瞄準（限制喺前方 ±72° 錐形，永遠唔會向後） |
| `F` | 開關 Autofire（預設 ON）；關閉時按住滑鼠左鍵 / 手掣 A 或 RT 才發射 |
| `Space` | Nova Ward（沿用舊 prototype 圓形衝擊波） |
| `P` / `Esc` | 暫停 / 繼續 |
| `R` | 暫停或結算畫面時重新開始 |

### 已實作（Phase 1）

- 玩家由固定 `z=4.5` 改為自由 X/Z 移動；支援 WASD、方向鍵、左搖桿 actions 同 Web 2D 虛擬操控桿。
- Runtime InputMap（`scripts/combat/combat_input.gd`）：`move_*`、`fire`、`toggle_autofire`、`nova`、pause/restart 及 F1–F5 debug actions 已預留。
- 瞄準：滑鼠 ray 投影到 XZ 平面 / 右搖桿方向，統一 clamp 到前方 ±72°；HUD 畫**虛線瞄準預覽**，顯示第一段及撞牆／頂閘反彈後第二段，bounce 點有菱形 marker。
- Autofire 預設 ON，`F` 可切換；關閉時需按住 fire。
- 實際射擊後 0.28s 內移動速度 ×0.65（−35%）；`PlayerStats.ignore_fire_penalty` 可取消（留畀之後 Swift Boots / Rapidist）。
- `BallDefinition` + `CombatData` 集中數值：8 種特殊波（Serrated / Ember / Frost / Venom / Spark / Heavy / Brood / Bomb）＋ small ball；各有原創 palette、外形參數、傷害倍率、速度倍率、冷卻、擊退。
- `BallPool` 波池：
  - 小波池 3 粒（由 `PlayerStats.small_ball_count` 控制）；特殊欄 4 格。
  - 每次發射：先揀 `ready_since` 最耐嘅 ready 特殊波；冇就揀最耐 ready 小波；全部未 ready 就唔發射。
  - 波離開 catch radius 後先 arm；入返 catch radius 即 ready（`on_ball_caught`）。
  - 接唔到出底部：特殊波 reload 1.4s；小波 reload 0.35s（`on_ball_expired`）。
  - Bomb 第一次命中即消耗，進入獨立 3.0s cooldown（並做基礎 AoE 爆炸）；之後才 ready。
  - 每粒波對每個敵人 0.22s hit cooldown。
- `ball.gd` 已移除舊 `TYPES` / 屬性 if-else；只做 XZ 物理、牆／頂反彈、敵人碰撞回呼及由 definition 讀取視覺；視覺沿用原本 3D 球體、軌道符文環、studs、spikes、halo、地面光暈、粒子拖尾、OmniLight。
- `CombatEvents`（`class_name CombatEvents`）已建立：`on_ball_fired`、`on_ball_hit_enemy`、`on_ball_bounce_wall`、`on_ball_caught`、`on_ball_expired`、`on_enemy_killed`（pre-wired event list）、`on_player_damaged`、`on_level_up`；`make_damage()` 產生統一 **DamageInfo**（source、base_damage、multiplier、is_critical、tags、status_effects、aoe_radius、knockback 等）。
- `Enemy.take_damage_info(info)` 已成為敵人統一傷害入口（暴擊 ×1.5、knockback、死亡）；舊 numeric `take_damage()` 只係 wrapper。
- HUD 更新：
  - 左上顯示角色標題、HP、`AUTOFIRE ON/OFF`；
  - 中央 4 格特殊欄顯示實際名字／狀態（READY / IN FLIGHT / RELOAD x.xS / COOLDOWN x.xS / CAUGHT!）／進度條；
  - 法球欄上方顯示 SMALLS 狀態燈；
  - 右下控制提示更新為 2D 移動、滑鼠／右搖桿瞄準、F、Space、P/R。
- 敵人命中閃光改為短暫擠壓／回彈（唔再用全白 material override），避免多波同時命中時成個敵人變白色光團。
- 臨時：現有 6 個舊 WAVES、敵人 AI 同舊元素效果（tide slow / ember splash / volt chain 等）已停用，等 Phase 2/3 用新資料重做；Nova Ward 仍然暫時用舊 wrapper 運作。

### Phase 1 主要數值（全部集中喺 `scripts/combat/combat_data.gd`）

| 常數 | 預設 |
| --- | --- |
| `BASE_DAMAGE` | 18.0 |
| `BASE_FIRE_INTERVAL` | 0.58s |
| `BASE_BALL_SPEED` | 11.2 units/s |
| `BASE_MOVE_SPEED` | 7.2 units/s |
| `BASE_SMALL_BALL_COUNT` | 3 |
| `BASE_CATCH_RADIUS` | 1.32 |
| `SMALL_RELOAD_TIME` / `SPECIAL_RELOAD_TIME` | 0.35s / 1.4s |
| `HIT_COOLDOWN` | 0.22s |
| `BASE_CRIT_CHANCE` / `CRIT_MULTIPLIER` | 0.05 / 1.5 |
| `FIRE_MOVE_MULT` / `FIRE_STATE_HOLD` | 0.65 / 0.28s |
| `AIM_MAX_ANGLE_DEG` | 72° |
| `PLAYER_ZONE_MIN_Z` / `PLAYER_ZONE_MAX_Z` | 1.2 / 5.0 |
| `PLAYER_WALL_MARGIN` | 0.85 |
| `STARTER_SPECIAL_IDS`（Phase 1 臨時） | serrated, ember, frost, bomb |

特殊波定義都在 `BALL_DEFS`；新增波：加一個 row（id、名字、damage/speed/size、reload、consume/cooldown/AoE、palette、`texture_id`、`visual_rings/studs/spikes`），喺 `pixel_art.gd` `_make_orb()` 加對應 palette，加入 starter/掉落即可，唔需要改 `ball.gd`。

## 專案結構（Phase 1 新增／修改）

```text
scripts/combat/
  combat_data.gd          [新] 所有 Phase 1 數值、8 特殊波 + small 定義、caps
  ball_definition.gd      [新] class_name BallDefinition
  ball_instance.gd        [新] class_name BallInstance（level/fused/evolved/effects 預留）
  player_stats.gd         [新] class_name PlayerStats（Phase 1 baseline；Phase 2 由角色/被動重算）
  combat_events.gd        [新] class_name CombatEvents + DamageInfo factory
  combat_input.gd         [新] runtime InputMap actions（WASD/方向鍵/手掣/fire/F/Space/F1-F5）
  ball_pool.gd            [新] class_name BallPool（小波池/特殊欄、launch priority、catch/reload、Bomb CD、HUD view）
  ball.gd                 [改] 只做 XZ 物理 + 視覺 + callbacks（唔再硬寫屬性效果）
  player.gd               [改] 2D X/Z 移動、滑鼠/右搖桿瞄準、±72° clamp、虛線預覽資料、F/manual fire、射擊減速
  enemy.gd                [改] take_damage_info(DamageInfo) + 舊 wrapper；命中改為擠壓回彈，移除白色 flash
  combat_scene.gd         [改] 建立 events/stats/ball_pool；_process 呼叫 ball_pool.update；舊 orb slots 移除
  hud.gd                  [改] 虛線瞄準預覽、新 orb rack/small status/controls、AUTOFIRE 狀態、2D 虛擬操控桿
  pixel_art.gd            [改] 新 orb_* palettes + texture dispatch
tools/
  test_phase1.gd          [新] Phase 1 針對性 gate test（46 checks）
  input_melee_test.gd     [改] 停用 pool 後測鍵盤/近戰
  playtest.gd             [改] Phase 1 輕量 autoplay smoke（唔再係舊 bot）
  capture.gd, states.gd   [改] 改名後路徑；states 仍可測 Boss/Nova/GameOver/restart
docs/                     README 截圖（WIP）
```

主場景結構不變：`CombatScene → WorldEnvironment / DirectionalLight3D / Camera3D / Arena / Player / Enemies / Balls / Effects / HUD (CanvasLayer)`。

## 驗證（實際跑過）

```powershell
$godot = "D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"

# Phase 1 gate（headless；46 checks，包括 2D 移動/夾位、aim clamp、preview 反彈、launch priority、
# catch/reload、Bomb cooldown、DamageInfo 欄位、hit cooldown、Autofire F、manual fire、35% penalty）
& $godot --headless --path . --script res://tools/test_phase1.gd

# 輕量 autoplay smoke（8s game time，非完整通關 bot）
& $godot --headless --path . --script res://tools/playtest.gd -- --duration=8 --speed=2

# 鍵盤 + 自然近戰（rendered window）
& $godot --path . --resolution 1280x720 --script res://tools/input_melee_test.gd

# 真實 rendered 截圖（0.45/1.6/3.4/6.2/9.5s）
& $godot --path . --resolution 1280x720 --script res://tools/capture.gd -- C:\temp\shots
```

已觀察結果：
- `tools/test_phase1.gd`：**PASS 46 / FAIL 0**（包括 launch 次序 `serrated, ember, frost, bomb, small, small, small`；7 粒全數空中接返；special reload 1.40s；small reload ~0.35s；Bomb 命中後 cooldown 3.0s 再 ready；hit cooldown 擋重複傷害；F toggle；手動 fire 一次；射擊減速 ratio 0.65；`ignore_fire_penalty` ratio 1.00）。
- `tools/input_melee_test.gd`：`INPUT_TEST moved_right=true moved_left=true nova_ok=true`；`MELEE_TEST hp 100 -> 94 took_damage=true`。
- `tools/states.gd`：Boss wave / Nova / Game Over / `R` 重開 / Pause+R 重開全部完成；`RESTART_TEST ok=true`、`PAUSE_RESTART_TEST ok=true`。
- `tools/playtest.gd --duration=8 --speed=2`：正常跑 8s，`fired=12, kills=3, misses=6, catches=1`（smoke，只證明 loop 無 error）。
- Headless `--import` 無 parse error；rendered capture 無 script error。
- Web build 已部署到 GitHub Pages（`gh-pages` commit `d797b35`，由 `main` commit `094a609` 匯出），並用 Playwright/Chromium 對 live URL 實測：滑鼠移去右上 → 虛線第一段 + 反彈；滑鼠移去玩家後方 → aim 仍然向前 clamp；`W+D` 可 2D 移動；`F` 關 Autofire 後 HUD 顯示 OFF，按住左鍵可手動發射；Web 2D 操控桿拖向左上可同時移動 X/Z；console 無 error / warning。
- 未做完整 6 分鐘/全波自動 bot 通關（依你要求唔每次跑）；`tools/playtest.gd` 已改為輕量 smoke。

## 未完成 / 已知限制（Phase 2–5）

- 未有角色選擇 / 3 個角色 / 6 屬性 / 經驗寶石 / 升級三選一 / reroll-banish-skip / 8 波 10 被動效果。
- 未有 FormationSpawner、Archer/Splitter/Spawner、Boss 三階段、arena 擴闊、鏡頭 framing 切換、Boss 血條/進度條。
- 未有 Fusion Reactor / Fission / Fusion / Evolution / 6 配方。
- 未有掉落金幣/材料/回血、`profile.json`、結算、F1–F5 debug 行為（actions 已預留，未接）。
- 現有敵人仍然係舊款 4 種 + 舊數值，舊 waves 係 Phase 1 臨時壓力來源；舊元素效果已停用。
- `Nova Ward`、敵人舊 attack 仍經舊 wrapper；Phase 2/3 會統一去 CombatEvents / DamageInfo。
- Web 操控桿只負責移動，未有觸控瞄準/觸控 fire 按鈕。
- 截圖 docs 未全部更新到 Phase 1 外觀；README 主要用目前 `preview_combat.png`。
