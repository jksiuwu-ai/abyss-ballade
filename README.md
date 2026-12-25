# ABYSS BALLADE — 2.5D 反彈波 Roguelite Prototype

Godot 4.8、100% GDScript、Compatibility renderer。原創 low-poly 3D 美術 + 程式生成 pixel 貼圖；
**目前進度：Phase 5（金幣 / 材料碎片 / 回血掉落、`user://abyss_profile.json` 永續檔案、Forge Workshop 永續升級、正式結算頁、F1–F5 debug 鍵）+ VESPER 角色替換（首位角色原創黑紫小惡魔魔女 3D 模型）+ 面向瞄準方向 + Web 雙虛擬操控桿（左下 MOVE / 右下 AIM / FIRE）+ 全戰場移動範圍 — Phase 1–5 全部完成**。Phase 1 核心操作 / 波池、Phase 2 角色 / 屬性 / 升級系統、Phase 3 敵人 / 編隊 / 6 關卡 / 三階段 Boss、Phase 4 Fusion Reactor / 6 融合波 / Fission / APEX Evolution 已完成；已 commit 並 push 到 `main`（`a0a0f35`），Web build 已部署到 GitHub Pages（`gh-pages` commit `dfb2ebc`，`index.pck` 441,000 bytes）。

> **VESPER 已上線**：首個角色換成 **VESPER**（圖片參考嘅黑紫長髮小惡魔魔女造型，內部 id 仍保留 `"wanderer"`；100% 原創 procedural 3D 模型）+ 任何時候面向瞄準方向；`main` `a0a0f35` 匯出 → `gh-pages` `dfb2ebc`，live `index.pck` 441,000 bytes、SHA256 同本地 export 一致，Chrome WebGL 2 實測角色選擇、開始遊戲、Web 右桿轉向，無 console exception。下面「VESPER 角色替換」一節有完整說明。

## 立即試玩（Web / VESPER + Phase 5 + 雙操控桿 + 全戰場移動）

### **https://jksiuwu-ai.github.io/abyss-ballade/**

> 已更新到 VESPER + Phase 5 + Web 雙操控桿 + 全戰場移動 build（`main` commit `a0a0f35` 匯出，部署喺 `gh-pages` commit `dfb2ebc`；`index.pck` 441,000 bytes）。用桌面或手機瀏覽器（WebGL 2）打開即可；詳細操作見下面。  
> 原始碼：https://github.com/jksiuwu-ai/abyss-ballade

![Combat](docs/preview_combat.png)

## 執行

- 用 Godot 4.8 開啟 `project.godot`（主場景 `res://scenes/combat/combat_scene.tscn`）
- 或：`Godot_v4.8-stable_win64.exe --path .`

### 操作

| 輸入 | 功能 |
| --- | --- |
| `W A S D` / 方向鍵 / 手掣左搖桿 / Web 左下虛擬操控桿 | 喺 **全個戰場**自由 2D 移動（X = 通道左右，到 lane 邊界減 0.55u；Z = -12.8（閘門前）至 6.1（底部 miss line），Boss 擴闊場地會跟隨加闊 X） |
| 滑鼠 / 手掣右搖桿 / Web 右下 **AIM / FIRE** 虛擬操控桿 | 瞄準（限制喺前方 ±72° 錐形，永遠唔會向後）；Web 右桿拖動方向即係射擊方向 |
| `F` | 開關 Autofire（預設 ON）；關閉時按住滑鼠左鍵 / 手掣 A 或 RT 才發射。Rapidist 強制 LOCKED ON，`F` 無效 |
| `1` `2` `3` / 點擊卡片 | 角色選擇畫面揀 VESPER（內部 id `wanderer`）/ RAPIDIST / PIERCER；升級 draft 時揀卡 |
| `R`（draft 中） | Reroll 當前 3 張卡（每局首 2 次免費，之後 15 / 30 / 45… gold） |
| `B`（draft 中） | 進入 / 取消 Banish 模式；再點卡片或按 `1` `2` `3` 永久 ban 走該 item（每局 2 次） |
| `S`（draft 中） | Skip 今次升級：+10 gold、回復 12% Max HP |
| `G` | 戰鬥中開 / 關 Fusion Reactor（打開時暫停戰鬥；Pause / draft / 結算期間無效） |
| Reactor：`1`–`6` / 點擊 recipe | 直接 Fusion 該配方（需要兩個 Lv3、非 in flight、未擁有結果） |
| Reactor：點擊 slot / `E` / `X` | 點擊 slot 選取；`E` 將 Lv3 fusion 波 Evolution 成 APEX；`X` 將 fusion 波 Fission 還原成兩個 Lv3 組件 |
| Reactor：`G` / `Esc` | 關閉 Fusion Reactor 返回戰鬥 |
| `Space` | Nova Ward（沿用舊 prototype 圓形衝擊波） |
| `P` / `Esc` | 暫停 / 繼續；draft 中 `Esc` 可取消 Banish 模式 |
| `R`（暫停 / 結算畫面） | 用同一角色重新開始 |
| `T`（角色選擇 / 結算畫面） | 開 / 關 **Forge Workshop**（永續升級）；`1`–`6` 或點擊卡片 / `BUY` 按鈕購買，`T` / `Esc` 或 `CLOSE` 關閉；角色選擇畫面右下角 Workshop 面板亦可點擊 |
| `F1`–`F5`（只限戰鬥中、未暫停） | Debug：`F1` 立即升一級開 draft、`F2` 開 Fusion Reactor、`F3` 清空當前波（照常計清場分並跳去下一波）、`F4` 無敵開關、`F5` 召喚強化 mini-boss |

### Web 雙虛擬操控桿（Web build）

- 左下 **MOVE** 桿控制 2D 移動（同原本一樣）；右下新增 **AIM / FIRE** 桿控制瞄準 / 射擊方向。
- 右桿拖動方向直接映射 X/Z 瞄準向量（上 = 正前方、左右 = 斜前），再由現有前方 ±72° 錐形 clamp 限制；HUD 虛線瞄準預覽即時跟隨。
- 支援真正多點觸控：左手按住 MOVE 同時右手拖 AIM / FIRE，兩個 pointer 獨立；觸控放手後保留最後瞄準方向（避免手機瀏覽器 emulated mouse 令瞄準跳位），重新拖動先會更新。桌面 Web 亦可用滑鼠按住拖動右桿。
- **左 MOVE 桿唔會搶瞄準**：Web 上用過 MOVE 桿／觸控或用滑鼠拖 MOVE 桿期間，`HUD.is_cursor_aim_allowed()` 會抑制滑鼠 cursor 投影（避免手機 emulated mouse 停喺左下 MOVE 桿，令角色一郁就自動瞄向左）；觸控用家由右 AIM 桿／touch lock 控制瞄準，桌面 Web 用家放開 MOVE 桿後再移動真滑鼠即可恢復 cursor 瞄準；鍵盤 WASD + 滑鼠及非 Web build 不變。
- 按住右桿時即使 Autofire OFF 都會強制射擊（放開即停）；`F` / 手掣 / 滑鼠原本操作不變，非 Web build 唔會顯示或啟用呢兩支桿。
- 戰鬥 HUD 改為左右垂直側欄：原本右上 Score / Relics / 控制提示同下方一整排全部移除，Web 左右虛擬桿保留；側欄 rect（y 116–466）完全避開左右操控桿 hit area（y ≥ 478），Web / 桌面用同一套對稱側欄座標。

> **本地跟進修正（未部署）**：① HUD 隱藏反射路徑青綠色虛線（只畫第一段金色瞄準線 + bounce 菱形 marker）；② 修正 Web 左 MOVE 桿開始移動時 emulated mouse 令瞄準跳向左邊（cursor aim gating；連 touch 點角色卡開始 run、滑鼠點卡殘留 cursor 都唔會搶 aim，`test_web_joystick` 43 → 82 checks）；③ 戰鬥 HUD 改版：取消下方一整排 + 右上所有 UI，玩家血量 UI 移去左邊垂直、戰鬥進度 UI 移去右邊垂直（見下面「戰鬥 HUD：左右垂直側欄」）。Live Pages 仍然係 `gh-pages` `dfb2ebc`（未含呢三項）。

### 全戰場移動（Web + 桌面）

- 角色移動範圍由原本下方 1.2–5.0 細區擴展到 **全個戰場**：
  - Z：`PLAYER_ZONE_MIN_Z = -12.8`（閘門前，Rift Gate 下方）至 `PLAYER_ZONE_MAX_Z = 6.1`（底部 miss line 附近）。
  - X：`lane_half_width - PLAYER_WALL_MARGIN`（margin 由 0.85 減至 0.55；普通關 ±3.95，Boss 擴闊關 ±5.15）。
  - Web 左 MOVE 桿 / 右 AIM 桿、鍵盤、手掣全部套用同一組 bounds。
- 敵人唔再被舊玩家區界線限制：`ENEMY_ZONE_MIN_Z = -14.1`、`ENEMY_ZONE_MAX_Z = 6.6`；敵人會由全場任何位置追擊玩家、唔會因為玩家走上上方而瞬間被拉去玩家前面；分離、分裂子體、Boss / Sporevent 召喚同 `spawn_enemy_at` 全部 clamp 到全場 bounds。
- 原有前方 ±72° 瞄準錐形不變；虛線瞄準預覽只顯示第一段金色瞄準線（反射路徑嘅青綠色虛線已隱藏），撞牆／頂閘嘅 bounce 菱形 marker 仍會即時跟隨（企近閘門時喺頂閘截斷）。

### VESPER 角色替換 + 面向瞄準方向

- **首位角色 VESPER（內部 id 仍係 `wanderer`）**：造型參考你提供嘅圖片（背向鏡頭、Q 版黑紫長髮小惡魔魔女），但**唔用外部圖片 / 素材**，全部喺 `player.gd._build_vesper_model()` 用 `PixelArt` primitives + runtime 生成幾何 / 材質砌成原創 low-poly 3D 模型：
  - 近黑長髮 + 紫色挑染（髮冠 sheen、後髮多束尖尾髮束、側髮束、瀏海）、頭頂左右彎曲紫角（三段漸細，角尖發光）、蒼白膚色（頭、肩、手臂、大腿）。
  - 深紫哥德洋裝（多層傘裙、淺紫荷葉邊、背後裙片 + 紫晶紋章、黑馬甲 + 背後交叉綁帶、泡泡袖、胸前小蝴蝶結）、腰後大蝴蝶結（黑紫緞帶 + 紫晶寶石，著喺長髮上面）、黑色過膝襪 + 短靴（紫色滾邊）。
  - 一對蝙蝠翼：runtime 三角化 + 擠出嘅雙面薄膜（外膜深紫、內膜亮紫）、翼骨、手腕紫晶同爪；idle / 移動 / Nova 時有拍翼動畫。
  - 右手黑色法杖（杖身、底座尖刺、紫色纏帶、小緞帶、暗金屬圓環 + 彎月爪 + 杖頂尖飾）托住明亮粉紫水晶寶珠；`StaffLight` 紫光 + `LanternGlow` 紫色 aura 跟隨角色面向旋轉。
  - 法杖寶珠 / 光暈 / 燈光顏色全部由 `_apply_model()` 切換；`CatchRing` 維持平放喺地面唔跟 yaw 轉，但主色變紫。
- **保留相容性**：`wanderer` id、6 屬性 5/5/5/5/5/5、起始 Serrated、所有 Phase 1–5 數值 / 平衡 / 事件 / 掉落不變。`CharacterDefinition` 新增 `model_id`；`CHARACTER_DEFS["wanderer"]["model_id"] = "vesper"`，Rapidist / Piercer 沿用原本燈籠守衛 3D 模型（`orbwarden`）。`display_name = "VESPER"`、`tagline = "TWILIGHT HEXER"`、卡片主色紫 `#c46bff`。
- **面向瞄準方向（任何時候跟 aim）**：`FacingRoot` 只負責 Y yaw，`ModelPivot` 保留原本 bob / lean / scale / cast / 死亡動畫；目標 yaw = `atan2(-aim_dir.x, -aim_dir.y)`（模型 local forward = `-Z`，aim 前方 = `(0,-1)` → yaw 0），用 `lerp_angle` exponential smoothing（`FACING_TURN_SPEED 15`）同 shortest arc，所以左轉右轉都經前方、唔會向後扭。
  - 瞄準仍然只可以喺既有 **±72° 前方錐形**內（`AIM_MAX_ANGLE_DEG 72` 不變）；鍵盤 / 滑鼠 / 手掣右搖桿 / Web 右下 AIM 桿全部共用 `aim_dir`，角色移動、停下、Autofire ON/OFF、Nova 時都會面向當前 aim；Web touch 放手鎖定方向後照樣保持面向。
  - 移動 lean 改為喺角色面向座標系分解：向住面向方向行 = 前傾，側移 = 側傾；長髮 / 蝴蝶結有轉向慣性擺動。
  - `reset_for_run()` 會按 `combat.character.model_id` 切換模型、重設 yaw / 燈光 / 動作，亦會 kill 舊死亡 tween；死亡後 `_process` 停止轉向、`CatchRing` 隱藏。
- **QA / 測試**：新增 `tools/test_vesper_facing.gd`（114 checks）同 rendered `tools/qa_vesper.gd`（13 張截圖：角色選擇 VESPER 卡、實戰 idle / 右 / 左 / 斜向、Web 雙桿、近鏡後 / 側 / 前 / 轉向 / Nova、Rapidist 舊模型對照）。

### 戰鬥 HUD：左右垂直側欄（本地最新，未部署）

- **戰鬥中移除嘅 UI**：下方一整排（Nova Ward 面板、4 格特殊波欄、`SMALLS` 狀態燈、桌面右下控制提示面板）同右上所有 UI（Score / Best / Gold / Mats 面板、Relics / Passives 面板、Web 右上控制提示面板）全部唔再繪製；`G` / `Space` / `P` 等快捷鍵本身維持不變（角色選擇、draft、Fusion Reactor、暫停、結算、Workshop 等 overlay 完全保留）。
- **左邊垂直：玩家血量 UI**（`_player_vital_panel_rect() = Rect2(16, 116, 82, 350)`，`_draw_player_vital_hud()`）：
  - 頂部角色名（依角色主色）+ 分隔線；中間 **垂直 HP 條**（`_player_hp_bar_rect() = Rect2(35, 146, 30, 224)`，4 段、由底向上填；≤60% 變金、≤35% 紅橙脈動 + 外框警示、回血 `_heal_flash` 變綠 + 綠色外框）；旁邊 **垂直 XP 條**（`_player_xp_bar_rect() = Rect2(71, 146, 8, 224)`，4 段、紫金脈動）。
  - 下方：`LV xx`（升級 `_level_flash` 金色）、大號目前 HP、`/ max HP`、AF 狀態（`AF ON` / `AF OFF` / Rapidist `AF LOCK`）。
  - 新增 `_vbar()` helper：垂直由底向上 fill、4 段刻度、高光邊；`_heal_flash` / `_gold_flash` / `_mat_flash` / `_floats` 等 state 保留（掉落浮字同 pickup 回饋照常）。
- **右邊垂直：戰鬥進度 UI**（`_combat_progress_panel_rect() = Rect2(1182, 116, 82, 350)`，`_draw_combat_progress_hud()`）：
  - `WAVE` 標題 + **6 段垂直關卡梯**（`_wave_step_rect(i) = Rect2(1194, 146 + i*22, 58, 16)`；每段用 `Data.stage_def(i).color`；已完成變暗、當前亮框 + 脈動外框 + 金菱形、未到暗格 + 編號）。
  - 大號 `xx/yy` 波次、`FOES nn`（剩餘敵人）或 intermission 時 `NEXT x.xS` 倒數、關卡標題（自動換行最多 2 行）。
  - Boss 在場時下半部顯示 Boss 名（phase 色）、Phase pips（點亮當前 phase）、8 段 Boss HP 條（`_boss_bar_rect() = Rect2(1194, 398, 58, 14)`）同百分比；底部 `TIME mm:ss`。
- **其他**：`_draw_banner()` 闊 band 改為只覆蓋中間 `x=104..1176`（y 154–252），唔遮左右側欄；Web 左下 MOVE / 右下 AIM 操控桿保留，側欄底部 y=466 距操控桿 hit area 頂部 y=478 有 12px 緩衝；`_draw()` 現時呼叫 `_draw_side_hud()`（取代 `_draw_top_hud` / `_draw_bottom_hud` / `_draw_passive_panel`），世界錨定嘅 aim preview、敵人血條、浮字、banner、joystick、所有 overlay 次序不變。

### 已實作（Phase 5）

- **局內掉落（`DropManager` 擴充 + `CombatData` 掉落表）**：Phase 2 XP 寶石以外，敵人死亡會按 `ENEMY_DEFS[kind].drops`（由 `EnemyDefinition` 解析）掉落金幣、材料碎片、回血微粒；全部用原創程序幾何 + 發光 billboard（唔用外部素材），有拋散 / 彈跳 / 磁力吸取 / 收集上限合併（唔會漏價值）：
  - **金幣（Gold Coin）**：金色八邊形硬幣 + 亮色內印 + 暖光暈；收集 → `upgrade_manager.gold`（受 `gold_find_mult` 加成，四捨五入最少 1），浮字 `+N G`、`_gold_flash` 脈衝（原本右上 `GOLD` 列已隨垂直 HUD 改版移除，浮字照常）、`on_gold_collected`（value / base / total / gold / position）。
  - **材料碎片（Material Shard）**：`ember_shard`（橙）、`frost_shard`（冰藍）、`void_ash`（紫）三色四棱水晶；收集 → `combat.materials[id]`，浮字 `+N EMBER/FROST/VOID`、`_mat_flash` 脈衝（原本 `MATS` 列已移除，浮字照常）、`on_material_collected`（id / amount / total / material_total / position）。權重 `MATERIAL_WEIGHTS` 0.38 / 0.34 / 0.28。
  - **回血微粒（Heal Mote）**：綠色光珠 + 淺色十字；收集 → `player.heal(amount)`（滿血都會被吸走但只回 0），浮字 `+N HP`、HP 數字變綠閃動、`on_heal_collected`（amount / healed / hp / total_healed / position）。
  - 掉落表（全部集中 `ENEMY_DEFS[*].drops` + `DROP_*` 常數；`DropManager.roll_drops(def)` 純資料 + 固定 seed `DROP_RNG_SEED 90210`，每次 `start_run` 重設，可重現）：

| 敵人 | gold（總值 / 金幣數） | 材料機率 / 數量 | 回血機率 / 总量（只在玩家受傷時先會掉） |
| --- | --- | --- | --- |
| MIRELING | 1–2 / 1 | 7% / 1 | 2.5% / 8 |
| SKITTER | 1–2 / 1 | 8% / 1 | 2% / 8 |
| STONEBRUTE | 4–7 / 3 | 30% / 1–2 | 10% / 14 |
| THORNCAST | 2–4 / 2 | 16% / 1 | 4% / 8 |
| GLOAMJELLY | 3–5 / 2 | 18% / 1 | 5% / 12 |
| MOTEJELLY | 1–2 / 1 | 8% / 1 | 2% / 6 |
| SPOREVENT | 4–6 / 3 | 28% / 1–2 | 10% / 14 |
| SPORELING | 1 / 1 | 4% / 1 | 1.5% / 6 |
| GRAVEMAW（Boss） | 24–34 / 6 | 100% / 4–6 | 100% / 30（2 粒） |

  - 場上上限 `DROP_MAX_GOLD 90` / `DROP_MAX_MATERIALS 48` / `DROP_MAX_HEALS 14`（XP 寶石照舊 200）；超出時合併入最新一粒或同類碎片，唔會漏價值。磁力半徑 = `stats.pickup_radius × 2.5`（`DROP_MAGNET_MULT`），收集半徑 `DROP_COLLECT_RADIUS 0.55`。
  - `CombatScene._on_enemy_died` 改為呼叫 `drop_manager.spawn_enemy_drops(def, pos)`（XP 寶石照 Phase 2 規則 + 新掉落）；Phase 2 嘅 `gem_count()` / `total_value()` / `total_collected` / `spawn_xp` / `on_xp_collected` 保持不變。收集計數：`total_gold_collected`、`total_gold_spawned`、`gold_coins_collected`、`total_materials_spawned/collected`、`shards_by_material`、`total_heals_spawned/collected`、`total_healed`。
- **永續檔案 `ProfileManager`（`scripts/combat/profile_manager.gd`）**：
  - 預設路徑 `user://abyss_profile.json`（`CombatData.PROFILE_PATH`），JSON 內容：`version`、`best_score`、`best_wave`、`last_character`、`currencies`（`ember_shard` / `frost_shard` / `void_ash` / `aether`）、`meta_levels`（6 個升級）、`lifetime`（runs / victories / kills / gold_collected / xp_collected / fusions / fissions / evolutions / play_time）、`history`（最近 `HISTORY_MAX 12` 局摘要）。
  - 寫入：先寫 `<path>.tmp` 再 rename 換入，失敗時 fallback 直接寫；`load_profile()` 對檔案唔存在 / 壞 JSON / 非 object JSON 一律安全 fallback 預設值（`last_load_error` 記錄原因）；`sanitize()` 會 clamp 負數、超上限等級、未知貨幣 / 角色 / 升級 id。
  - 舊 `user://abyss_ballade.cfg` 仍然保留（`_load_best` 會同 JSON profile best 取較大值；正常模式 `_save_best` 照寫 cfg，`--script` sandbox 模式唔寫）；profile best 只會喺結算 `record_run()` 入帳。
  - **測試隔離**：用 `--script` 啟動（gate tests / QA 工具）時 `CombatScene` 會將 profile 設成 **in-memory only（`disk_enabled = false`）**，唔會讀寫玩家真實 `user://abyss_profile.json`；需要真 JSON I/O 時可加 `-- --profile=<path>`（覆蓋路徑並啟用磁碟）或呼叫 `configure_storage(path, true)`。`test_phase5.gd` 用獨立臨時檔 `user://abyss_profile_test_p5.json` 測寫入 / 重載 / 損壞復原，完結時刪除，最後再檢查真實 profile 檔案完全無被改動。
- **永久貨幣 & Forge Workshop 永續升級（`META_UPGRADE_DEFS`）**：
  - 結算時局內收集到嘅材料 1:1 入帳做永久貨幣；未用完嘅局內 gold 每 `AETHER_GOLD_COST 5` 轉 1 `aether`（餘數忽略）。`currencies` 四種：EMBER / FROST / VOID / AETHER。
  - Workshop 可用 `profile.permanent_bonuses()` 直接餵入 `PlayerStats.recalculate(character, passives, permanent_bonuses)`（Phase 2 已預留嘅第 3 個參數），`CombatScene.start_run` / `refresh_stats` 每次都會套用；另 `UpgradeManager.sync_meta_rerolls()` 喺開局加免費 reroll、`skip_draft()` 金幣 × `gold_find_mult`、`DropManager` 查 `gold_find_mult` / `xp_gain_mult`：

| Upgrade | 最高 Lv | 加成 key | 每級總值 | 費用（每級，累進；其餘等級見 `META_UPGRADE_DEFS`） |
| --- | --- | --- | --- | --- |
| WARDED SOUL | 5 | `max_hp_add` | +10 / +20 / +30 / +40 / +50 Max HP | Lv1 EMBER 2；之後 EMBER + FROST / VOID |
| EMBER EDGE | 5 | `damage_mult` | x1.04 / x1.08 / x1.12 / x1.16 / x1.20 base damage | Lv1 EMBER 3；之後 EMBER + VOID / FROST |
| MAGNET SIGIL | 4 | `pickup_radius_add` | +0.25 / +0.50 / +0.75 / +1.00u pickup radius | Lv1 FROST 2；之後 FROST + EMBER / VOID |
| GILDED PACT | 4 | `gold_find_mult` | x1.10 / x1.20 / x1.30 / x1.40（金幣同 skip gold） | Lv1 EMBER 2 + FROST 2；之後加 VOID |
| SCHOLAR LAMP | 4 | `xp_gain_mult` | x1.08 / x1.16 / x1.24 / x1.32 XP | Lv1 VOID 1 + FROST 2；之後加 EMBER |
| FORTUNE CHARM | 2 | `reroll_free_add` | 每局 +1 / +2 次免費 draft reroll | Lv1 FROST 3 + VOID 1；Lv2 FROST 6 + VOID 3 + EMBER 4 |

  - `buy_meta(id)`：即時扣款、升一級、**立即儲存**；`can_buy_meta` / `next_meta_cost` / `permanent_bonuses` / `next_meta_hint` 查詢；emit `on_meta_purchased`。
  - 沒買任何升級時全部 key 缺席 → `PlayerStats` 行為同 Phase 4 完全一致（舊 gate 46 / 166 / 116 / 130 全部照過）。
- **角色選擇畫面 profile strip + Workshop UI（`hud.gd`）**：
  - 角色選擇底部新增 `WARDEN PROFILE` strip（BEST / WAVE / RUNS / VICTORIES / FOES / FUSIONS / EVOS / 四種貨幣 / LIFETIME GOLD / META LEVELS / 儲存位置）同右邊 `FORGE WORKSHOP` 按鈕面板（`[T] OPEN` + 下一個可買升級提示）；原本 3 張角色卡位置不變，`1` `2` `3` 或點卡照舊直接開始。
  - **Forge Workshop overlay**（`T` / 點面板打開，`T` / `Esc` / `CLOSE` 關；`_workshop_open` 模態）：header 顯示四種貨幣 bank，3×2 六張升級卡（名、tagline、等級 pip、CURRENT BONUS、NEXT LV 效果、COST 每種貨幣需求同「擁有量足夠」著色、`BUY [n]` / `NEED MORE SHARDS` / `MAXED` 按鈕）；`1`–`6` 或點卡 / 按鈕購買，成功有買入訊息、金光、`buy` 音效；唔夠 / 已滿級有 `deny` 音效同訊息；底部 lifetime record strip（runs / victories / foes / gold / fusions / fissions / evolutions / best / meta levels / 儲存位置）。
  - Workshop 可以喺角色選擇或者結算畫面打開（戰鬥中 / draft / reactor 唔開得）；打開時所有其他鍵（包括 `R`）唔會誤觸。
- **正式結算頁（`_draw_end_overlay` 重做 + `CombatScene._settle_run`）**：
  -  Victory / Game Over 都會叫 `_settle_run(result)`：整理 summary（角色、result、score、wave_reached、kills、time、level、gold_collected / gold_unspent、materials、xp / heals / fusions / fissions / evolutions、catches / misses）→ `ProfileManager.record_run()` 入帳材料 + 未用 gold 轉 aether、更新 best score / best wave / last_character / lifetime / history、儲存 → 放 `combat.last_settlement` 並 emit `on_run_settled`。`_end_saved` guard 確保重複呼叫 `_trigger_game_over` / `_trigger_victory` / `_settle_run` 唔會重複入帳。
  - 結算面板（`_settlement_rect() = Rect2(170, 78, 940, 572)`）：header（VICTORY / DEFEAT // RUN SETTLED + 標題），左邊 FINAL SCORE（破紀錄有 `NEW BEST!` + `BANKED TO PROFILE`）、BEST SCORE、8 項 run stat（wave reached / foes felled / time / level / orb catches / missed orbs / run gold collected / heals picked / fusions / evolutions）同三個材料 chip；右邊 **PERMANENT REWARDS** 面板（四種貨幣 `+gain` 同 `BANK n`、`UNSPENT GOLD → AETHER`、RUN TOTALS、LIFETIME、NEXT FORGE TARGET 同貨幣 `need (HAVE x)` 費用 + `READY TO FORGE - PRESS [T]` / `KEEP DELVING` 提示、BEST SCORE / BEST WAVE）；底部 `[R]` 重開提示（沿用舊文案）+ `[T] FORGE WORKSHOP`。
  - `R` 由結算 / 暫停重開照舊（`restart_run()` reload scene、沿用角色）；`R` / `T` 流程已用真鍵盤事件測過。
- **F1–F5 debug 鍵（`CombatInput` 原有 actions，Phase 5 正式接線）**：`HUD._unhandled_input` 只喺 `state == "playing"` 且未暫停、唔喺 reactor / draft 模態時，將 F1–F5 交去 `CombatScene.handle_debug_action(action)`；角色選擇 / draft / reactor / 結算 / 暫停中一律無效，亦唔會影響正常流程：
  - `F1` `debug_level_up`：加足夠 XP 即刻升一級開 draft（經正常 `UpgradeManager.add_xp` / `on_level_up`）。
  - `F2` `debug_reactor`：開 Fusion Reactor（Reactant modal 照常暫停；header message 顯示 `DEBUG: REACTOR OPENED`）。
  - `F3` `debug_checkpoint`：清空當前波（敵人 / spawn queue / 投射物，冇擊殺分），之後行正常 `_on_wave_cleared()`（清場分、`best_wave`、intermission、下一波自動開始；最後一波照常入 victory 流程）。
  - `F4` `debug_invincible`：toggle `combat.debug_invincible` / `player.debug_invincible`（`Player.apply_damage` 直接擋所有傷害）；浮字 `INVINCIBLE ON/OFF`、`select` 音效；`start_run` / `reset_for_run` 會重設，唔會入 profile。
  - `F5` `debug_miniboss`：喺玩家前方 `DEBUG_MINIBOSS_Z -4.6` 召喚 `brute` 強化版（`hp_mult 2.4`、`damage_mult 1.4`、`DEBUG_MINIBOSS_*` 常數），照正常敵人掉落 / 計分；浮字 `DEBUG MINI-BOSS`。
- **新 SFX（`sfx.gd` 全部即時合成）**：`gold`（雙音金幣）、`material`（三音水晶琶音）、`heal`（上行治療音）、`buy`（Workshop 鍛造音）。
- **新 events（`CombatEvents.EVENTS`）**：`on_gold_collected`、`on_material_collected`、`on_heal_collected`、`on_run_settled`、`on_meta_purchased`。
- **QA / 測試**：`tools/test_phase5.gd`（217 checks）同 rendered `tools/qa_phase5_ui.gd`（8 張截圖：角色選擇 profile strip、Workshop overlay / 購買後、drops live、victory / game over 結算、結算開 Workshop、F4 + F5）。

### 已實作（Phase 4）

- **Fusion Reactor modal**（`scripts/combat/fusion_manager.gd` + HUD overlay）：
  - 戰鬥中按 `G` 開啟（或 `Esc` / `G` 關閉），會 `get_tree().paused = true` 暫停戰鬥；菜單暫停、draft、結算期間唔可以開。
  - 左邊 4 個 **Forge Slot** 卡片顯示目前特殊波（BASE / FUSION / APEX、等級、READY / IN FLIGHT、可否 Evolve / Fission）；中間右邊列出 **6 條 Fusion Recipes**，每條顯示兩個輸入波（名 + 等級 / MISSING / IN FLIGHT）、結果波、效果摘要、可用狀態同原因（例如 `NEEDS SERRATED Lv3`、`RESULT ALREADY OWNED`、`IN FLIGHT`）；可用配方有金色 `[n] FUSE` 按鈕。
  - 鍵盤：`1`–`6` 直接 Fusion 對應配方；點擊 slot 選取；`E` Evolution；`X` Fission；`G` / `Esc` 關閉。滑鼠 / 觸控：點 recipe row 直接 Fusion、點 slot 選取、點底部 `EVOLVE [E]` / `FISSION [X]` / `CLOSE [G]` 按鈕。
  - Fusion Reactor overlay 底部按鈕列（`EVOLVE [E]` / `FISSION [X]` / `CLOSE [G]`）同 header action message 維持不變；戰鬥 HUD 原有嘅右下控制提示已隨下方一整排移除。
  - 每次動作即時 replay 音效（`upgrade` / `levelup` / `split` / `select` / `deny`）、overlay header 顯示 action message 同 flash；Banner 以外的 HUD 正常運作不受影響。
- **6 個原創融合波**（`FUSION_BALL_DEFS` / `FUSION_RECIPES`，`BallDefinition.is_fusion = true`；`special_ids()` 仍然只係 8 個基礎波，融合波唔會喺 draft 做「新特殊波」出現）：

| 配方（兩個 Lv3 基礎波） | 融合波 | Lv1 DMG mult | 效果 | 備註 |
| --- | --- | --- | --- | --- |
| SERRATED + EMBER | **CINDERFANG** | x1.35 | Bleed + Burn | 命中同時疊流血同燃燒 |
| FROST + VENOM | **HOARFANG** | x1.15 | Frost + Venom | 冰凍 + 劇毒 |
| SPARK + BROOD | **SPARKHIVE** | x1.18 | Chain + Brood | 連鎖 + 生成 temporary ball |
| HEAVY + BOMB | **SIEGEBREAKER** | x2.45 | Bomb AoE | 首擊爆炸 2.1u → Lv2 2.4u → Lv3 2.7u，55% / 65% / 80% hit damage，消耗後 4.0s cooldown |
| SERRATED + FROST | **RIMEBITE** | x1.12 | Bleed + Frost | 流血 + 冰凍 |
| EMBER + VENOM | **PYREBLOOM** | x1.10 | Burn + Venom | 燃燒 + 劇毒 |

  - 每個融合波有自己 `level_notes`（3 級明確數字：每級 +35% DMG 同對應效果數值）、原創 palette / `orb_*` 程序貼圖、`FusionRing` 額外環。
  - 融合波由 Lv1 開始，可經 draft「upgrade special ball」升到 Lv3（`UpgradeManager` 對已擁有 fusion 波產生 upgrade 卡，卡面用 fusion `level_notes`；Lv3 / 已進化後唔再出升級卡）。
- **Fusion 規則**：
  - 需要兩個指定基礎波都擁有、都達到 **Lv3**、都唔係 `in_flight`，而且未擁有結果融合波。
  - 成功後消耗兩個組件：結果融合波 Lv1（`fused = true`, `evolved = false`）放入第一個組件格，另一格清空成 `empty` + ready；立即 `refresh_stats` 重建效果組件、emit `on_ball_fused`；音效 / header message。
  - 融合波可以重複取得組件後再 Fusion 另一條；同一融合波同時只可擁有一隻（`RESULT ALREADY OWNED`）。
- **Fission**：
  - Reactor 可將擁有嘅融合波還原成原本兩個 **Lv3** 基礎組件（第一個組件放回原本 slot，第二個放進另一空格）；`fused` 融合波消失，emit `on_ball_fissioned`。
  - 限制：融合波唔可以 `in_flight`；兩個組件唔可以已經喺其他 slot 擁有（`COMPONENT ALREADY OWNED`）；需要至少一個空閒 slot（`NO FREE SLOT`）；每次 Fission 計入 `fissions_done`。
- **Evolution（APEX）**：
  - 擁有嘅融合波升到 **Lv3** 後可喺 Reactor 按 `E` / 點 `EVOLVE` 或點擊該 slot 進化（`evolved = true`）；已進化顯示 `ALREADY APEX`；`in_flight` 時不可進化。
  - APEX 效果（constants 全部在 `CombatData`）：`EVOLVED_DAMAGE_MULT 1.30`（`BallInstance.get_damage_multiplier()`）、`EVOLVED_SPEED_MULT 1.08`（`get_speed_multiplier()`）、`EVOLVED_RELOAD_MULT 0.85`（特殊波 reload / consume cooldown 經 `BallPool`）、`EVOLVED_EFFECT_MULT 1.25`（`EffectComponent.power_scale()`：流血層數 / 上限 / 每層傷害、燃燒 / 劇毒 dps、冰凍機率 / 時間 / 增傷、連鎖傷害 / 範圍、Brood 機率、Bomb 傷害 / 半徑、Ricochet / Corpse Charge 數值）。
  - 進化後 `BallInstance.display_name()` 加 `" APEX"`（例如 `CINDERFANG APEX`）、`is_max_level()` 為 true、唔再出 draft 升級卡；波體加金色額外環；emit `on_ball_evolved`（Fusion Reactor slot 仍顯示 `APEX` / 金框；原本戰鬥 HUD 下方波欄嘅 `APEX` badge 已隨該欄移除）。
  - Reactor 統一顯示 `APEX BONUS: DMG x1.30  SPEED x1.08  RELOAD x0.85  EFFECTS +25%`。
- **其他整合**：
  - `CombatScene` 新增 `fusion_manager`，`start_run` reset（關閉 reactor、清零 counters、清空狀態）；`ball_pool.get_hud_slots()` 加 `evolved` / `fusion` / `display_name`；`UpgradeManager` 用 `is_max_level()` 處理融合 / 進化波；`CombatEvents` 新增 `on_ball_fused`、`on_ball_fissioned`、`on_ball_evolved`。
  - `EffectComponent` 新增 `evolved` / `power_scale()`，由 `EffectRegistry` / `CombatScene.rebuild_effects()` 根據 `inst.evolved` 傳入；所有 9 個 effect component 已套用 scaling（Phase 2/3 基準 `power_scale = 1.0` 時數值保持不變，舊 gate tests 全部照過）。
  - `PixelArt` 新增 6 個 `orb_*` 融合 palette：`orb_cinderfang`、`orb_hoarfang`、`orb_sparkhive`、`orb_siegebreaker`、`orb_rimebite`、`orb_pyrebloom`。
  - `qa_phase4_ui.gd` rendered QA 截圖工具；`test_phase4.gd` gate test。

### 已實作（Phase 3）

- **EnemyDefinition 9 種敵人目錄**（`scripts/combat/enemy_definition.gd` + `CombatData.ENEMY_DEFS`，每種有 score / XP / AI / pattern 數據；舊 `Enemy.TYPES` 同 `ENEMY_XP_DROPS` 已移除）：
  - 原有 4 種改由 definition 驅動：`MIRELING`、`SKITTER`、`STONEBRUTE`（brute）、`GRAVEMAW`（三階段 Boss），數值 / XP / 行為保持相容。
  - **THORNCAST**（新，ranged）：血量 44、遠程 7.4u、windup 0.48s、每 2.65s 射一發追蹤 thorn projectile（速度 5.4）；保持距離、太近（<2.7u）會後退、中距離會輕微左右 strafe；專屬綠色蘆葦弓手原創模型。
  - **GLOAMJELLY**（新，splitter）：血量 88，死亡分裂成 2 隻 `MOTEJELLY`（血量 ×0.70、傷害 ×0.65，child 不會再分裂）；青藍發光果凍原創模型。
  - **MOTEJELLY**：血量 34、速度 1.38 的小果凍（split 出嚟嘅子體）。
  - **SPOREVENT**（新，spawner）：血量 122、速度 0.42，hold 7.6u；每 2.9s（首隻 1.2s）生一隻 `SPORELING`，同時最多 4 隻存活、整場最多生 10 隻；肥大紫孢囊 + 根部 + 橙色呼吸孔原創模型。
  - **SPORELING**：血量 18、速度 1.55 的小蘑菇孢子兵。
- **FormationSpawner**（`formation_spawner.gd`）：7 種陣式 `line` / `v` / `arc` / `pincer` / `columns` / `scatter` / `single`；全部座標 clamp 到即時 lane 寬度，scatter 用固定 seed 可重現；產生 `{t, type, x, formation}` timed queue。橫向 spacing / spread / center_x 按 `lane_half / 4.5` 比例放大，配合擴闊後嘅 lane，敌人本體尺寸不變。
- **StageDirector 6 個原創關卡**（`stage_director.gd` + `STAGE_DEFS`；`CombatScene._start_wave` 經 director 取關卡 / 佇列 / arena framing）：

| Wave | Title / Subtitle | Arena half-width | Camera zoom | 主要編排 |
| --- | --- | --- | --- | --- |
| 1 | MIRELING SCOUTS / THE DEEP STIRS | 6.60 | 1.00 | line + v Mirelings |
| 2 | THORNCAST RIDGE / ARROWS IN THE REEDS | 6.60 | 1.00 | arc Skitters、line Mirelings、columns Thorncasts |
| 3 | GLOAMJELLY BLOOM / EVERY DROP SPLITS | 6.97 | 1.03 | pincer Skitters、v Gloamjellies（會分裂）、line Thorncasts |
| 4 | SPOREVENT GARDEN / THE NEST BREATHES | 7.33 | 1.06 | line Sporevents、arc Gloamjellies、pincer Skitters、scatter Mirelings |
| 5 | THE CRIMSON PRESS / HOLD THE LANE | 7.70 | 1.09 | columns Brutes、pincer Skitters、v Thorncasts、line Mirelings、scatter Gloamjellies |
| 6 | GRAVEMAW / THE GATE OPENS ITS EYE | 8.36 | 1.13 | line Skitters、line Mirelings、single GRAVEMAW |

- **競技場擴闊 + 鏡頭 framing 切換**：
  - `CombatScene.lane_half_width` 由關卡設定（6.6 → 8.36）；玩家 X 界限、波撞牆界限、敵人 / 投射物 / 掉落物界限、敵人分離全部動態跟隨。
  - `Arena` 以 6.6 半闊（13.2 闊 lane、13.6 闊地板）建構；地磚 period 4.6 world（約 11–12 塊大石橫跨 lane）；後期 stage 依 `lane_half_width / 6.6` 橫向擴闊（程序生成地板、懸崖、火盆、符文門跟隨），令波同 Boss 有更闊走位空間。
  - 初始 stage：`arena.scale.x = 1.0`、鏡頭位置 (0, 17, 11)、FOV 52、zoom 1.0 不變；玩家 / 敵人本體 model scale、半徑、Label3D 尺寸 frozen。
  - 鏡頭依關卡 `camera_zoom` 平滑拉遠（base pos × zoom、FOV 52 → 約 55），`start_run` 重置；HUD 保持 2D 固定位置。
  - 每個關卡開始 emit `on_wave_started`（index / title / lane_half_width / queue_count / formations）。
- **敵人 AI 資料驅動**（`enemy.gd`）：melee 保持原版貼身攻擊（lane bias + telegraph ring + lunge），新加 ranged / spawner / boss branch；所有敵人共用 Phase 2 status（凍結會停止移動、攻擊、windup、召喚、Boss 特殊攻擊；灼燒 / 毒繼續 tick）。
- **敵人投射物系統**（`enemy_projectile_manager.gd`）：原創發光球 + 錐形尾原創幾何體；支援 `aimed` / `fan` / `ring` pattern；最多 140 粒；碰撞、壽命、出界清理；命中經統一 DamageInfo（tags `["enemy","projectile","ranged"]`）；emit `on_enemy_projectile_fired` / `on_enemy_projectile_hit`；關卡清場 / 結算 / Boss 死亡會清空。
- **GRAVEMAW 三階段 Boss**（`boss_phases` 完全由 data 控制）：
  - Phase I（HP > 66%）：原本近戰 + 每 4.2s 3 連扇形彈（±28°）。
  - Phase II（≤ 66%）：speed ×1.12、attack interval ×0.88、damage ×1.10；進場召喚 2 隻 Skitter；每 3.3s 5 連扇形彈；每 9.5s 再召喚 2 隻 Skitter。
  - Phase III（≤ 33%）：speed ×1.24、attack interval ×0.78、damage ×1.20；進場召喚 3 隻 Sporeling；每 2.6s 12 粒環形彈幕；每 7.5s 再召喚 3 隻 Sporeling。
  - 每次轉階段核心 / 眼睛 / 燈光 / 血條顏色改變，emit `on_boss_phase_changed`；CombatScene 播放衝擊波、閃光、震動、`boss_roar`、浮字同 banner；Boss 死亡清空場上投射物。
  - HUD Boss 血條重做：名 / 稱號 / 當前 Phase、3 個 Phase pip、Phase 顏色、8 段血條；敵人血條寬度改由半徑計算。
- **統一敵人攻擊 / Nova Ward / 玩家受傷至 DamageInfo + CombatEvents**：
  - 敵人近戰經 `CombatEvents.make_damage()` 建 DamageInfo（source = enemy kind、tags `["enemy","melee"]`）→ emit `on_enemy_attack` → `CombatScene.damage_player_info(info)` → `Player.take_damage_info(info)`；`on_player_damaged` payload 附上 `damage_info`。
  - 敵人投射物同樣經 `damage_player_info(info)`；`Player.apply_damage(amount, source_info={})` 保留作內部統一套用（Plating / damage_taken_mult 照常運作）。
  - `Nova Ward` 唔再用 legacy `e.take_damage(...)`：改為 `CombatEvents.make_damage()`（source `nova_ward`、tags `["player","nova","aoe"]`、aoe_radius 隨 Intelligence AoE mult 增加）→ `Enemy.take_damage_info(info)`。
  - `CombatScene.damage_player(amount, enemy)` 變成向後兼容 wrapper，會先轉成 DamageInfo 再叫 `damage_player_info`。
  - 新增 event IDs：`on_wave_started`、`on_wave_cleared`、`on_enemy_spawned`、`on_enemy_summon`、`on_enemy_split`、`on_enemy_attack`、`on_enemy_projectile_fired`、`on_enemy_projectile_hit`、`on_boss_phase_changed`。
- 新增程序音效：`enemy_shot`、`split`；新增 QA 截圖工具 `qa_phase3_ui.gd` 及 gate test `test_phase3.gd`。

### 已實作（Phase 2）

- **3 個原創角色**（`CharacterDefinition`，`CHARACTER_DEFS`）：
  - **VESPER**（內部 id `wanderer`；原 WANDERER，已替換成黑紫小惡魔魔女 3D 造型）：六屬性 5 / 5 / 5 / 5 / 5 / 5，平衡型，起始特殊波 **SERRATED**。
  - **RAPIDIST**：End 4 / Str 4 / Ldr 5 / Spd 6 / Dex 5 / Int 5；起始 **EMBER**；fire interval ×0.50、damage ×0.75、Autofire 強制 ON 且 `F` 無法關閉、無視射擊移動減速、±5° 瞄準擴散。
  - **PIERCER**：End 5 / Str 6 / Ldr 6 / Spd 5 / Dex 4 / Int 6；起始 **VENOM**；所有波穿刺敵人直到撞牆、damage ×0.85。
- **6 屬性 → 衍生數值**（`PlayerStats.recalculate()`，全部常數在 `CombatData`）：
  - Endurance：Max HP = 60 + End × 8（基準 5 = 100）。
  - Strength：Base damage = 8 + Str × 2（基準 5 = 18）。
  - Leadership：small-ball 數量 = 3 + floor(max(0, Ldr−5)/3)；small-ball 傷害每點 +4%（每 3 點多一粒）。
  - Speed：move speed = 6.2 + Spd × 0.2；ball speed = 9.2 + Spd × 0.4。
  - Dexterity：fire interval = 0.58 × 5 / Dex；reload 時間 ×5/Dex；crit chance = 2% + Dex × 0.6%。
  - Intelligence：AoE radius / damage、status damage、passive damage 每點 +6% / +8% / +6%。
- **8 款特殊波效果**，每款由 `scripts/combat/effects/` 的小型 `EffectComponent` 經 `CombatEvents` 統一掛載（`EffectRegistry` 對應 effect ID；`ball.gd` 完全冇 hardcode 效果；`BallPool` 只做通用 consume / cooldown，Bomb AoE 已搬入 `BombEffect`）：
  - SERRATED → Bleed：命中共加 2 層（上限 8、5s）；任何波直接命中流血敵人時，每層流血額外造成 10% base damage；Lv2/3 傷害同效果逐級加強。
  - EMBER → Burn：命中加 1 層（上限 3、3s），每秒每層 22% base damage。
  - FROST → Frost：25% 機率冰凍 1.2s（Boss 減半）；冰凍敵人停止移動 / 攻擊 / windup，受到所有來源傷害 +20%。
  - VENOM → Poison：每層上限 5、6s，每秒每層 14% base damage。
  - SPARK → Chain：命中後向範圍內最近 2 個敵人跳電（3.5u），45% 傷害、每跳 ×0.8 falloff。
  - HEAVY：純數值重型波（2.2× 傷害、0.65× 速度、高擊退）。
  - BROOD → Brood：30% 機率生成 temporary small ball（場上上限 6 粒）。
  - BOMB → Bomb：首次命中即 AoE 爆炸（半徑 1.85u，55% 該下傷害），之後消耗並 3.0s cooldown。
  - 每粒特殊波每升一級：傷害 ×1.35（Lv3 ×1.70），效果參數按 `EFFECT_PARAMS` 逐級加強（例如 Bleed 層數 / 上限 / 每層傷害、Freeze 機率等）；升級卡文字直接列出目標等級數字。
- **10 個被動**（`PassiveDefinition` / `PassiveInstance`，每局 4 格、每件上限 Lv3；數值由 `PlayerStats` 通用套用）：
  - `RAPID TRIGGER`：fire rate +15% / +32% / +52%。
  - `SWIFT BOOTS`：move speed ×1.12 / ×1.25 / ×1.40，並取消射擊移動減速。
  - `MAGNET CORE`：catch radius +0.20 / +0.42 / +0.68u；XP pickup / magnet radius +0.50 / +1.00 / +1.60u。
  - `CRIT LENS`：crit chance +6% / +13% / +22%。
  - `LAUNCH SPRING`：ball speed ×1.12 / ×1.25 / ×1.42。
  - `RICOCHET RUNE`（effect component）：每次撞牆疊 1 層，+12% / +16% / +20% 下一擊傷害（上限 3 / 4 / 5 層），命中後消耗全部層數。
  - `BLAST POWDER`：AoE radius 同 damage ×1.15 / ×1.32 / ×1.55。
  - `VITALITY`：Max HP +20 / +45 / +75，升級時即時回復增加嘅 Max HP 差額。
  - `PLATING`：受到傷害 ×0.92 / ×0.84 / ×0.75。
  - `CORPSE CHARGE`（effect component）：敵人死亡時爆炸，對 2.0 / 2.4 / 2.9u 內敵人造成 90% / 125% / 165% base damage。
- **擊殺 → 經驗寶石 → 升級 draft**（`DropManager`、`UpgradeManager`）：
  - 敵人死亡按種類掉落 XP 寶石（總值 `ENEMY_XP_DROPS`）；寶石進入 pickup radius ×2.5 磁力範圍會飛向玩家，碰到即收集（`on_xp_collected`）。
  - XP 滿即升級（XP 曲線 `xp_to_next(level)`），暫停戰鬥並開 3 張升級卡 draft（`get_tree().paused`；LV 條、卡面效果即時更新）。
  - 卡類：新特殊波（4 特殊格有空位才出）、升級特殊波、新被動（4 被動格有空位才出）、升級被動；物品擁有上限一件、單次 draft 不重複、已滿級物品唔出、空格滿就唔出新裝備；每張卡有明確下一級數字文字（`level_notes` / `upgrade_texts`）。
  - 每局首 2 次 reroll 免費，之後 gold 價 15 → 30 → 45…（`R` 或點按鈕）；每局 2 次 banish，ban 走嘅 item 永久唔再出現在任何 draft（`B` 進入模式再揀卡）；skip 立即 +10 gold、回復 12% Max HP。
  - 一次過夠 XP 升多級會排隊逐個 draft 處理；Vitality 等 Max HP 提升會即時回復增加量。
- **戰鬥 HUD（即時 draw，沿用原創 pixel 風格；本地最新改為左右垂直側欄）**：
  - 左邊垂直 **玩家血量 UI**：角色名、垂直 HP 條（4 段、由底向上）、垂直 XP 條、`LV xx`、大號目前 HP / max、AF 狀態（`AF ON` / `AF OFF` / Rapidist `AF LOCK`）。
  - 右邊垂直 **戰鬥進度 UI**：`WAVE` header + 6 段關卡梯（每段用對應關卡色）、`xx/yy` 波次、`FOES nn`／intermission `NEXT x.xS`、關卡標題（最多 2 行）、Boss 名 / Phase pips / 8 段 HP 條 / 百分比、`TIME mm:ss`。
  - 下方一整排（Nova Ward、特殊波欄、`SMALLS`、控制提示）同右上所有面板（Score / Best / Gold / Mats、Relics / Passives、控制提示）已移除；相關 pickup flashes / floats / `BallPool.get_hud_slots()` 資料仍保留。
  - 敵人 HP 條：冰凍冰藍框、減速標記、流血 / 燃燒 / 毒狀態色點（世界錨定，不變）。
  - 角色選擇畫面：3 張角色卡（起始波、6 屬性 bar、規則、快捷鍵 / 點擊）；升級 draft 畫面：3 張升級卡 + reroll / banish / skip 按鈕 + banish 模式提示；支援滑鼠、觸控、鍵盤 `1` `2` `3`、`R`、`B`、`S`、`Esc`。
  - 敵人 `Enemy` 新增 status API（`add_status/get_status/has_status/status_list`），狀態逐 frame tick 經 `CombatEvents.tick_status` 派發；統一回傳 `DamageInfo` 套用冰凍增傷。
  - 新增程序合成 SFX：`xp`、`levelup`、`upgrade`、`select`、`deny`。

### 已實作（Phase 1）

- 玩家由固定 `z=4.5` 改為自由 X/Z 移動；支援 WASD、方向鍵、左搖桿 actions 同 Web 2D 虛擬操控桿。
- Runtime InputMap（`scripts/combat/combat_input.gd`）：`move_*`、`fire`、`toggle_autofire`、`nova`、pause/restart 及 F1–F5 debug actions 已預留。
- 瞄準：滑鼠 ray 投影到 XZ 平面 / 右搖桿方向，統一 clamp 到前方 ±72°；HUD 畫**虛線瞄準預覽**：只顯示第一段金色瞄準線（反射路徑嘅青綠色虛線已隱藏），撞牆／頂閘嘅 bounce 菱形 marker 保留；`build_aim_preview()` 資料仍保留 2 段畀 marker / 測試使用。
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
- HUD 更新（本地最新改版）：
  - 左邊垂直欄顯示角色名、垂直 HP 條 / 數值、垂直 XP 條、`LV`、AF 狀態；
  - 右邊垂直欄顯示 6 段關卡梯、波次 `xx/yy`、FOES／NEXT、關卡標題、Boss 名 / Phase pips / HP 條、TIME；
  - 下方一整排（Nova Ward、特殊波欄、`SMALLS` 狀態燈、控制提示）同右上所有面板已移除；Web 左右虛擬桿保留。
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
| `PLAYER_ZONE_MIN_Z` / `PLAYER_ZONE_MAX_Z` | -12.8 / 6.1（全個戰場，Phase 5 後期由 1.2 / 5.0 擴闊） |
| `PLAYER_WALL_MARGIN` | 0.55（原 Phase 1 為 0.85） |
| `STARTER_SPECIAL_IDS`（Phase 1 臨時） | serrated, ember, frost, bomb |

特殊波定義都在 `BALL_DEFS`；新增波：加一個 row（id、名字、damage/speed/size、reload、consume/cooldown/AoE、palette、`texture_id`、`visual_rings/studs/spikes`），喺 `pixel_art.gd` `_make_orb()` 加對應 palette，加入 starter/掉落即可，唔需要改 `ball.gd`。

## 專案結構（Phase 1–5 新增／修改）

```text
scripts/combat/
  combat_data.gd              [新→改] 所有數值：Phase 1 球定義、Phase 2 角色 / 6 屬性公式 / 10 被動 / EFFECT_PARAMS / draft 經濟常數、Phase 3/4 敵人 / 關卡 / 6 融合配方 / 融合波定義 / evolved 常數、Phase 5 PROFILE_PATH / CURRENCY_IDS / META_UPGRADE_DEFS / DROP_* / DEBUG_* 常數 + 9 種敵人 drops 表
  ball_definition.gd          [新] class_name BallDefinition（effects / level_notes）
  ball_instance.gd            [新] class_name BallInstance（fusion / evolved / APEX 傷害、速度、reload multiplier）
  character_definition.gd     [新→改] class_name CharacterDefinition（加 model_id）
  passive_definition.gd       [新] class_name PassiveDefinition（modifiers / effects / upgrade_texts）
  passive_instance.gd         [新] class_name PassiveInstance
  player_stats.gd              [新→改] class_name PlayerStats.recalculate(character, passives, permanent_bonuses)；Phase 5 第 5 步套用永久加成（max_hp_add / damage_mult / pickup_radius_add / gold_find_mult / xp_gain_mult / reroll_free_add / damage_taken_mult）
  combat_events.gd            [新→改] class_name CombatEvents + DamageInfo factory + EffectComponent 派發 / hit modifiers / status tick / RNG；Phase 5 新增 on_gold_collected / on_material_collected / on_heal_collected / on_run_settled / on_meta_purchased
  effects/                    [新] EffectComponent + EffectRegistry + bleed / burn / frost / venom / spark(chain) / brood / bomb / ricochet / corpse_charge（Phase 4：evolved / power_scale 1.25）
  upgrade_manager.gd          [新→改] class_name UpgradeManager（XP、draft、reroll、banish、skip、卡片套用、4 被動格；Phase 4 支援融合波升級；Phase 5 skip gold × gold_find_mult、sync_meta_rerolls()）
  fusion_manager.gd           [新] class_name FusionManager（Reactor modal、Fusion / Fission / Evolution、配方狀態查詢）
  profile_manager.gd          [新] class_name ProfileManager（Phase 5：user://abyss_profile.json 讀寫 / sanitise、永久貨幣、meta 升級購買 / 永久加成、record_run 結算、history / lifetime、next_meta_hint）
  drop_manager.gd             [新→改] class_name DropManager（Phase 2 XP 寶石；Phase 5 金幣 / 三色材料碎片 / 回血微粒：程序模型、掉落表 roll_drops、磁力吸取、收集分流、上限合併、計數）
  enemy_definition.gd         [新→改] class_name EnemyDefinition（9 種敵人 / AI / 投射 pattern / 3 階段 Boss data view；Phase 5 drops 掉落表欄位 gold_* / material_* / heal_*）
  formation_spawner.gd        [新] class_name FormationSpawner（line / v / arc / pincer / columns / scatter / single）
  stage_director.gd           [新] class_name StageDirector（6 關卡、佇列、arena width / camera zoom 查詢）
  enemy_projectile_manager.gd  [新] class_name EnemyProjectileManager（敵人投射物、fan / ring / aimed、統一傷害）
  combat_input.gd             [新] runtime InputMap actions
  ball_pool.gd                [新] class_name BallPool（小波池 / 特殊欄、launch priority、catch/reload、通用 consume/cooldown、temporary brood balls、HUD view）
  ball.gd                     [改] 只做 XZ 物理 + 視覺 + callbacks（無 effect hardcode）；Phase 4 fusion ring / APEX 金色環
  player.gd                   [改] 2D X/Z 移動、瞄準、射擊減速、Rapidist autofire lock / ignore slow、apply_damage 回傳實際傷害、reset_for_run；Phase 5 debug_invincible（F4）；VESPER 版本：FacingRoot 面向 aim（±72° 錐形內）+ VESPER procedural 3D 模型 + 舊 Orbwarden 模型切換
  enemy.gd                    [改] Phase 3：EnemyDefinition 驅動、melee/ranged/spawner/boss AI、分裂/召喚、3 階段 Boss、新原創模型、DamageInfo + status API
  combat_scene.gd             [改] Phase 3/4：StageDirector / projectile manager、動態 lane_half_width + arena 擴闊、鏡頭 zoom/framing、Boss phase handler、統一 damage_player_info / Nova DamageInfo、fusion_manager；Phase 5：profile_manager / _permanent_bonuses / _settle_run / last_settlement / handle_debug_action（F1–F5）/ _debug_clear_wave
  hud.gd                      [改] 戰鬥 HUD 改為左右垂直側欄（左：玩家血量／XP／LV／AF；右：6 段關卡梯／波次／FOES／Boss／TIME；移除下方一整排同右上全部面板；`_vbar` 垂直 gauge；banner band 避開側欄）+ Phase 2 overlay + Phase 3 Boss 讀數 + Phase 4 Fusion Reactor overlay；Phase 5：角色選擇 profile strip + Forge Workshop、正式結算頁、pickup feedback state、Workshop / F1–F5 / T 鍵 input routing
  sfx.gd                      [改] 新增 xp / levelup / upgrade / select / deny / enemy_shot / split；Phase 5 新增 gold / material / heal / buy 程序音效
  pixel_art.gd                [改] orb_* palettes + texture dispatch（Phase 4 新增 6 個融合 orb palette）
tools/
  test_phase1.gd              [改] Phase 1 gate（46 checks；起始改為單一 Serrated）
  test_phase2.gd              [新] Phase 2 gate（166 checks：角色/屬性/被動/效果/XP/draft/reroll/banish/skip/HUD routing）
  test_phase3.gd              [新] Phase 3 gate（116 checks：EnemyDefinition / FormationSpawner / StageDirector / 擴闊鏡頭 / 遠程 / 分裂 / 召喚 / Boss 3 階段 / 統一 DamageInfo）
  test_phase4.gd              [新] Phase 4 gate（130 checks：6 融合配方 / Fusion Reactor modal / Fission / Evolution APEX / evolved scaling / Siegebreaker / draft / HUD input）
  test_phase5.gd              [新] Phase 5 gate（217 checks：掉落表 / roll 分佈 / 金幣・材料・回血生成同收集 / 上限 / profile JSON 讀寫同損壞復原 / meta 升級同永久加成 / start_run 套用 / 結算入帳同防重複 / Workshop 同角色選擇 input / F1–F5 debug / R 重開 / 真實 profile 零改動）
  qa_phase2_ui.gd             [新] rendered QA 截圖工具（角色選擇 / draft / banish mode / live HUD / pause）
  qa_phase3_ui.gd             [新] rendered QA 截圖工具（Thorncast Ridge / Sporevent Garden / Gloamjelly split / Boss Phase II-III / Crimson Press）
  qa_phase4_ui.gd             [新] rendered QA 截圖工具（Fusion Reactor / APEX / Siegebreaker fuse / fission / 融合 + APEX 波 live HUD）
  qa_phase5_ui.gd             [新] rendered QA 截圖工具（角色選擇 profile strip / Workshop overlay / 購買後 / drops live / victory 同 game over 結算 / 結算開 Workshop / F4 + F5 debug；用輸出資料夾內獨立 qa_profile.json）
  test_web_joystick.gd        [新] Web 雙虛擬操控桿 gate（82 checks：右下 AIM / FIRE 桿、多點觸控、touch 放手鎖定方向、滑鼠拖桿、Autofire OFF 按住射擊、錐形 clamp、左右垂直側欄 layout（精確 rect、對稱、避開左右桿 hit area）、舊 upper-right / bottom-row helper 已移除、左 MOVE 桿 / 滑鼠拖 MOVE 桿唔會搶瞄準、cursor aim gating、touch 點角色卡 / 滑鼠點角色卡開始 run 嘅 stale cursor 防護、reset 重設 gate）
  test_combat_hud_layout.gd   [新] 戰鬥 HUD 垂直側欄 gate（45 checks：左右側欄 / HP / XP / 6 段關卡梯 / Boss bar 精確 rect、垂直排列與對稱、避開 Web 左 MOVE / 右 AIM 桿 hit area 同 caption、舊 top/bottom/passive HUD helper 已移除、新 `_draw_side_hud` / `_vbar` 存在、6 個 overlay rect 同 draw func 保持不變、pickup flash / float / banner / reset 相容、wave_count 6、桌面 / Web 同一 layout）
  qa_web_aim_joystick.gd      [新] rendered QA 截圖工具（Web 雙桿 idle / 同時拖動 / 左移動右瞄準）
  test_arena_bounds.gd        [新] 全戰場移動 gate（29 checks：角色 top/bottom/wide X bounds、擴闊場、敵人全場追擊 / 分離 / 召喚 / 分裂位置、頂部掉落 / 瞄準預覽）
  qa_full_arena.gd            [新] rendered QA 截圖工具（角色企近閘門頂部 / 左邊界中段 / 右下底角）
  test_vesper_facing.gd       [新] VESPER 模型 / 面向 gate（114 checks：角色資料、model_id、模型部件 / 配色 / 材質、只顯示對應模型、yaw 平滑 / shortest arc / ±72° clamp、Web 右桿面向、側移 lean、Rapidist / Piercer 舊模型照跟 aim、reset / 死亡凍結 / 死亡 tween 清理、受擊閃白）
  qa_vesper.gd                [新] rendered QA 截圖工具（VESPER 角色選擇、實戰 idle / 左右 / 斜向瞄準、Web 雙桿、模型近鏡後 / 側 / 前 / 左右面向 / Nova、Rapidist 舊模型對照）
  qa_vertical_hud.gd          [新] rendered QA 截圖工具（垂直 HUD：wave1 正常、低血 + heal 閃、wave 4 中段進度、intermission NEXT 倒數、Boss Phase II 讀數、Web 雙桿、pause / character select / draft / Fusion Reactor overlay 回歸）
  input_melee_test.gd         [改] 停用 pool 後測鍵盤 / 近戰
  playtest.gd                 [改] 輕量 autoplay smoke
  capture.gd, states.gd       [改] 舊截圖 / 狀態（Boss、Nova、Game Over、restart）工具
docs/                         README 截圖
```

主場景結構不變：`CombatScene → WorldEnvironment / DirectionalLight3D / Camera3D / Arena / Player / Enemies / Balls / Effects / HUD (CanvasLayer)`。正常開啟主場景會先顯示角色選擇（暫停狀態）；用 `--script` 執行 QA / 測試工具會自動以 VESPER（內部 id `wanderer`）開始，亦可用 `-- --character=rapidist|piercer` 指定。

## 驗證（實際跑過）

```powershell
$godot = "D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"

# Phase 1 gate（headless；46 checks）
& $godot --headless --path . --script res://tools/test_phase1.gd

# Phase 2 gate（headless；166 checks）
& $godot --headless --path . --script res://tools/test_phase2.gd

# Phase 3 gate（headless；116 checks）
& $godot --headless --path . --script res://tools/test_phase3.gd

# Phase 4 gate（headless；130 checks）
& $godot --headless --path . --script res://tools/test_phase4.gd

# Phase 5 gate（headless；217 checks；--script 模式下 profile 係 in-memory sandbox，唔會掂真實 user://abyss_profile.json）
& $godot --headless --path . --script res://tools/test_phase5.gd

# Web 雙虛擬操控桿 gate（headless；82 checks）
& $godot --headless --path . --script res://tools/test_web_joystick.gd

# 戰鬥 HUD 垂直側欄 gate（headless；45 checks）
& $godot --headless --path . --script res://tools/test_combat_hud_layout.gd

# 全戰場移動 gate（headless；29 checks）
& $godot --headless --path . --script res://tools/test_arena_bounds.gd

# VESPER 模型 / 面向 aim gate（headless；114 checks）
& $godot --headless --path . --script res://tools/test_vesper_facing.gd

# 輕量 autoplay smoke（16s game time，非完整通關 bot）
& $godot --headless --path . --script res://tools/playtest.gd -- --duration=16 --speed=2

# 鍵盤 + 自然近戰 / 狀態流程（rendered window）
& $godot --path . --script res://tools/input_melee_test.gd
& $godot --path . --script res://tools/states.gd -- C:\temp\states_shots

# Phase 2 rendered 截圖（角色選擇、draft、banish mode、live HUD、pause）
& $godot --path . --script res://tools/qa_phase2_ui.gd -- C:\temp\qa_phase2

# Phase 3 rendered 截圖（Thorncast Ridge、Sporevent Garden、Gloamjelly split、Boss Phase II/III、Crimson Press）
& $godot --path . --script res://tools/qa_phase3_ui.gd -- C:\temp\qa_phase3

# Phase 4 rendered 截圖（Fusion Reactor、APEX、Siegebreaker fuse、fission、live HUD）
& $godot --path . --script res://tools/qa_phase4_ui.gd -- C:\temp\qa_phase4

# Phase 5 rendered 截圖（profile strip、Forge Workshop、購買後、drops live、victory / game over 結算、結算開 Workshop、F4 + F5）
& $godot --path . --script res://tools/qa_phase5_ui.gd -- C:\temp\qa_phase5

# Web 雙操控桿 rendered 截圖（idle、雙手同時拖動、左移動右瞄準）
& $godot --path . --script res://tools/qa_web_aim_joystick.gd -- C:\temp\qa_web_aim_joystick

# 全戰場移動 rendered 截圖（頂部閘門 / 左邊界 / 右下底角）
& $godot --path . --script res://tools/qa_full_arena.gd -- C:\temp\qa_full_arena

# VESPER rendered 截圖（角色選擇、實戰瞄準面向、Web 雙桿、模型近鏡）
& $godot --path . --script res://tools/qa_vesper.gd -- C:\temp\qa_vesper

# 垂直 HUD rendered 截圖（正常 / 低血 / 中段 / intermission / Boss / Web 雙桿 / overlay 回歸）
& $godot --path . --script res://tools/qa_vertical_hud.gd -- C:\temp\qa_vertical_hud

# 正常啟動（唔用 --script）仍然會停喺角色選擇畫面；可用 -- --profile=<path> 指定 profile JSON
```

已觀察結果：
- `tools/test_phase1.gd`：**PASS 46 / FAIL 0**（VESPER 沿用原 Wanderer 數值 / Phase 1 完全一致；起始負載為單一 Serrated + 3 個空槽）。
- `tools/test_vesper_facing.gd`：**PASS 114 / FAIL 0**，覆蓋：
  - 角色資料：`CHARACTER_IDS` / `DEFAULT_CHARACTER_ID` 不變、`wanderer` → `display_name VESPER` / `tagline TWILIGHT HEXER` / 紫色卡面 / `model_id "vesper"`、6 屬性 5×6 / Serrated starter / 中性 traits / 衍生數值（100 HP、18 dmg、7.2 移速、0.58 interval）不變；Rapidist / Piercer 資料與 `model_id "orbwarden"` 不變。
  - 模型：138 個 procedural mesh、57 個必要部件節點齊全（HairPivot / HairCap / 5 束尖尾髮束 / 4 條紫挑染 / 髮冠 sheen / 左右角三段 / 左右蝙蝠翼 membrane + inner + wrist + claw / 腰後蝴蝶結 + 寶石 + 尾帶 / 裙 + 荷葉邊 + 裙片 + 馬甲 + 上身 / 襪 + 靴 / 法杖 + 圓環 + 彎月爪 + 尖飾 + 寶珠 + glow）；髮色近黑、副髮束偏紫、挑染自發光紫、膚色蒼白自發光、裙深紫、荷葉邊亮紫、角尖紫光、翼膜雙面 runtime 擠出、法杖寶珠粉紫高光、燈光紫色、每個實體 mesh 有材質；`wanderer` 只顯示 Vesper group、Rapidist / Piercer 只顯示舊 Orbwarden group 並還原 teal 燈 / accent / 寶珠。
  - 面向：初始 yaw 0；右 aim clamp 到 −72°、單 frame 只轉一部分（平滑）、0.96s 內收斂到目標、`FacingRoot` forward 對齊 aim；由右轉左經 0°（shortest arc、無繞後）、每 frame 最大步幅 < 40°；對角 ±30°、向前、向後拖（clamp ±72°）全部對齊；`FacingRoot` 只轉 Y、Player root 與 pivot yaw 保持 0。
  - Web 實 frame：右 AIM 桿 → `aim_dir` (0.951, −0.309)、角色面向右；拖到左 → 面向左；放手 touch 鎖定、Autofire OFF 下 idle 唔射擊但面向保持；左 MOVE 桿移動 0.95u 時面向仍跟 aim；向上拖回前方面向 0°。
  - 側移 / lean：向 72° 面向方向前行 = 前傾（lean_x ≈ −6、lean_z 細）；世界向上移動 = 模型座標側移（lean_z ≈ +8.5）；pivot 無 yaw lean、面向不被移動搶走。
  - 切換 / reset / 死亡：reset 清零 yaw / 目標 / 轉速 / root rotation / pivot pose / scale / 寶珠位置 / 燈光能量 / 翼 rest pose；Rapidist 同 Piercer 用舊模型照樣面向右 / 左 aim；死亡後 `CatchRing` 隱藏、面向凍結（即使 aim 改變）、舊 tween 照常倒下；同一場景 restart 會 restore alive / visible / facing 並 kill 舊 death tween（0.3s 後 pivot z = 0）；Vesper 受擊扣血、所有部件用 hit flash material override、flash 完恢復 base material。
- `tools/test_phase2.gd`：**PASS 166 / FAIL 0**，覆蓋：
  - 3 角色 catalog、8 特殊波 / 10 被動 / effect ID 對應、等級文字含數字、每級 +35% 傷害。
  - 6 屬性公式、3 角色實際數值 / 特性（Rapidist 實測 fire interval 0.29、damage 12、F 鍵無法關 Autofire、射擊減速 ratio ≈1.0、24 次發射最大 spread 4.7° 內；Piercer 起始 Venom、穿刺 return pass、damage 12.75 = 17×0.75）。
  - 8 種效果實戰檢驗：Bleed 層數 / 疊加 / 上限 / 每層額外傷害、Burn 上限 3 / 3s / tick、Frost 觸發 / 冰凍 +20% 增傷 / 停止移動同 windup / 解凍恢復、Venom 上限 5 / tick 公式、Spark 跳 2 個最近目標同 falloff、Brood 生成 temporary ball 同上限 6、Bomb AoE 55% / 消耗 / 3s cooldown、Ricochet 撞牆疊層上限 / 命中消耗 / Lv3 5 層 +100%、Corpse Charge 死亡爆炸 90% / 範圍。
  - 10 個被動 Lv1 / Lv3 數值、被動效果組件註冊 / 重建、Plating 對玩家實際減傷、Vitality 升級回血。
  - 擊殺掉 XP 寶石、磁力範圍內外行為、收集加 XP、XP 滿自動暫停開 3 卡 draft、卡池規則（滿格 / 滿級 / 重複 / banish 排除）、reroll 2 次免費後 15→30→45、banish 2 次永久排除、skip +10 gold 同 12% Max HP 回血、4 種卡實際套用、多級連續 draft、HUD 真實鍵盤 / 滑鼠事件 routing（暫停中 `1/2/3`、`R`、`B`、`S`）。
- `tools/test_phase3.gd`：**PASS 116 / FAIL 0**，覆蓋：
  - EnemyDefinition 9 種 catalog / XP 對齊 / legacy 4 種數值保留 / Thorncast ranged、Gloamjelly split→2 Motejelly、Sporevent→Sporeling（cap 4 / total 10）、Gravemaw boss 3 phases thresholds 100/66/33% 同 fan3→fan5→ring12 pattern。
  - FormationSpawner 7 種陣式幾何 / clamp / 時間排序 / scatter seed 重現；6 關卡 queue 全部合法、種類、排序、界限；新敵人（Thorncast / Gloamjelly / Sporevent）正確出現喺對應關卡。
  - 競技場擴闊：stage 0 6.6 / 1.0，stage 3 (index 3) 7.3333 / 1.06 + queue 16，boss stage 8.36 / 1.13 + queue 9；Arena.scale.x 對應（initial 1.0、stage 3 ≈ 1.1111、boss ≈ 1.2667）；formation 橫向間距按 `lane_half / 4.5` 比例放大；實際 call `_update_camera` 後 camera y/z 後移、FOV 變寬；stage 0 重置。
  - Thorncast 實戰：進入 windup → 發射 1 粒 projectile（event payload）→ 擊中靜止玩家扣 6（DamageInfo source / tags）→ 玩家側移會 miss；遠距離前進、太近後退。
  - Gloamjelly 死亡分裂 2 隻 Motejelly（HP 34×0.70、DMG 6×0.65、左右分開、XP gems 總值 14、child 不再分裂）。
  - Sporevent 首次召喚 sporeling、2.9s interval、凍結時停止召喚、存活 cap 4、total 上限 10 後 timer 9999 停產、10 次 summon events。
  - Boss 3 階段：Phase1 fan3 / 4.2s、Phase2 65% 轉場 + 2 Skitter + fan5 + colour/core 改變、Phase3 32% 轉場 + 3 Sporeling + ring12 + 12 粒投射物 + 7.5s 週期召喚、Boss 死亡清空投射物 + boss_enemy 清空。
  - 統一 DamageInfo：Brute 近戰 13 傷害、`on_enemy_attack` 完整欄位 + tags `enemy/melee`、`on_player_damaged` 附 damage_info；Nova Ward 對 brute 扣 26 且 `last_damage_info.source == "nova_ward"`、tags `player/nova/aoe`、aoe_radius 4.8。
  - Live AI smoke：6 種新舊敵人（Thorncast / Sporevent / Gloamjelly / Motejelly / Sporeling / Gravemaw）喺真實 frame loop 運行 3.4s，Thorncast 同 Boss 各自動發射投射物、Sporevent 自動生 Sporeling、無 runtime error。
  - 清場流程：`on_wave_cleared`、+score、+8 heal、intermission 2.35 / next stage、boss stage clear pending -2、victory best_wave 6。
- `tools/test_phase4.gd`：**PASS 130 / FAIL 0**，覆蓋：
  - 6 條融合配方資料（輸入 / 結果唯一、全部輸入係 8 個基礎波、fusion def 有 3 級 numeric notes、`special_ids()` 仍然 8 個）；6 個融合波 DMG / effects / Siegebreaker 4.0s cooldown / 2.1u explosion；phase 4 常數。
  - Reactor modal：開 / 關暫停、重複開、Pause menu 期間不可開、draft 期間不可開、開始新 run reset counters、HUD rect 幾何。
  - **全部 6 條配方逐條實測**：缺組件 / 輸入未到 Lv3 / 組件 in-flight 都會鎖；兩個 Lv3 ready → Fuse 成 Lv1 fusion（第一格安裝、第二格 empty、效果組件重建、`on_ball_fused`、`fusions_done`），result owned 後再 Fuse 被擋；再 Fission 還原成兩個 Lv3 基礎組件（`on_ball_fissioned`、`fissions_done`）。
  - Guards：已有結果波擋重複融合、冇空位 `NO FREE SLOT`、重複組件 `COMPONENT ALREADY OWNED`、非融合波 / 壞 index 拒絕、Evolution 需要 Lv3 同 not in-flight、`evolve_slot_preferred` 選格 / fallback。
  - Evolution + effect scaling：Cinderfang Lv3 primary = 18 × 1.35 × 1.70；APEX 後 ×1.30（`CINDERFANG APEX`、speed ×1.08、reload ×0.85、`is_max_level`），bleed 層數 4 → 5 / per-stack 0.18 → 0.225、burn dps 0.40 → 0.50、燃燒 tick 9.0、effect component `evolved = true` / `power_scale = 1.25`、`on_ball_evolved`。
  - Siegebreaker runtime：Lv1 首擊 44.1、附近 burst 24.255（55%）、4.0s cooldown；APEX Lv3 primary 97.46、burst 97.46（80% × 1.25）、cooldown 3.4s（×0.85）、遠敵不受影響。
  - Draft / BallPool：融合波唔會做新特殊波、draft 提供 Lv1→2 / Lv2→3 升級（numeric text）並重建 effect level；APEX 後冇升級卡；HUD slot 報 `evolved` / `fusion` / `display_name`；APEX 特殊波 miss reload = 1.4 × 0.85。
  - HUD input：真實 `G` 開 Reactor、`1` fuse、`X` fission、`G` / `Esc` 關；滑鼠點 slot 選取、點 `EVOLVE` / `CLOSE` / recipe row；draft 期間真實 `G` 被忽略。
- `tools/test_phase5.gd`：**PASS 217 / FAIL 0**，覆蓋：
  - 啟動設定：預設路徑 `user://abyss_profile.json`；`--script` → in-memory、正常啟動 → 磁碟、`--profile=<path>` 覆蓋；四種永久貨幣、aether 轉換率、材料權重 / 顏色。
  - Meta catalog：6 個升級、費用 / 數值 / 文案長度一致、只准用合法貨幣、max level（5/5/4/4/4/2）；無 shard 唔可以買；買入即扣款、升級、`save_count +1`、`permanent_bonuses()` 即時更新；滿級唔可再買亦唔會扣錢；混合費用缺一種都買唔到；`warded_soul` Lv1–5 → `max_hp_add` 10–50；`gilded_pact` Lv2 → ×1.20。
  - 永久加成 → `PlayerStats.recalculate`：中性 `{}` 同 Phase 4 一致（Wanderer 100 HP / 18 dmg / 1.5 pickup；Rapidist ×0.75；Piercer 20×0.85）；套用 warded 3 + ember_edge 2 + magnet 2 + gilded 2 + scholar 1 + fortune 2 → max HP 130、base damage 19.44、pickup 2.0、gold ×1.2、xp ×1.08、reroll +2；Rapidist（Str 4）×0.75×1.08 = 12.96、HP 92+10 = 102，其他公式不變。
  - Profile JSON（獨立臨時檔）：檔案唔存在 → 預設；寫入後 `JSON.parse_string` 可讀、bests / last_character / meta_levels / currencies / lifetime / history 完整 roundtrip；`.tmp` 清理；壞 JSON / 非 object JSON → 預設 + `last_load_error = invalid_json`；部分壞值（負數、超上限等級、未知角色 / 貨幣 / 升級、history 非 array）全部 clamp / 忽略；history 上限 12 且最新喺最後；未滿 5 gold → 0 aether、14 gold → 2 aether。
  - 掉落表：9 種敵人 drops 全部合法；Boss 100% 材料 / 回血、gold 24–34、4–6 材料、30 heal / 2 粒；Mireling 1–2 gold / 7% / 2.5%；同一 seed roll 結果完全一致；Brute 600 次 roll：gold 4–7、chunks 合法、材料 roll 173/600（每次 1–2）、回血 roll 57/600、三種材料全部出現；Boss 120 次 roll 全部 4–6 材料 + 30 heal + 2 chunks；`roll_drops(null)` 安全。
  - 掉落生成 / 磁力收集：4 gold 拆 2 粒 → 飛向玩家 → `upgrade_manager.gold +4`、`total_gold_collected = 4`、2 次 `on_gold_collected`（payload base / value / total / gold）、HUD 金幣 pulse + 浮字；磁力外金幣留喺地面；三色材料各 2 粒 → `combat.materials` 各 +2、`total_materials_collected = 6`、`shards_by_material` / `on_material_collected` 對應 id；非法 material id 忽略；扣血到 60 後 2 粒回血微粒（總 12）→ HP 72、`total_healed = 12`、`on_heal_collected` ×2（healed 6）；滿血收集回 0 但照計；XP 寶石照舊拆 2 粒 / 磁力收集 / `on_xp_collected`，唔會影響 gold / materials；上限：金幣 90（120 總值照保留）、碎片 48（70 總值）、回血 14（40 總值）全部合併 overflow；`clear()` 清空全部 list。
  - 場景內敵人死亡掉落：4 隻 Mireling → 4 粒 XP 寶石（總值 16）+ 金幣（6 gold / 4 粒）、滿血唔掉回血；Boss（玩家先扣到 40 HP）→ 6 粒金幣 26 gold、2 個碎片 node 合共 5 材料（EMBER 3 / FROST 2）、2 粒回血微粒合共 30、XP 5 粒合共 40；磁力收集後 gold / materials / HP（40 → 70）正確。
  - Meta 實戰套用：購買後 `start_run` → max HP 130 / HP 130、base damage 19.44、pickup 2.0、免費 reroll 4 次；XP 寶石 10 → 10.8 XP（scholar）；5 gold 硬幣 → 6 gold（gilded）；第三次 reroll 仍然免費（fortune +2）；skip gold 10 → 12；Rapidist 保持 traits（12.96 dmg / 122 HP / 0.29s / autofire locked）；reset profile 後回復 baseline。
  - 結算：game over 時 materials 3/2/1 + 未用 gold 17 → gains 3/2/1/3 aether、bank 3/2/1/3、level 5 / kills 12 / time 95.5 / gold 31 / gold_unspent 17、fusions 2 / fissions 1 / evolutions 1 / catches 7 / misses 3、lifetime runs 1 / kills 12 / fusions 2、history 1、best 1234 / wave 3 / last_character wanderer、`new_best_score = true`、meta_hint = warded_soul 可買、`on_run_settled` 1 次；再次 `_trigger_game_over` / `_settle_run` 唔會重複入帳或發 event，game over 後傷害 = 0；victory：bonus 500 + HP×3 → score 5800 = best、wave_reached 6、gains 1/0/2/1 aether、lifetime victories 1、best score 5800 由結算入帳、panel `Rect2(170, 78, 940, 572)` 喺 1280×720 內、payload 24 個欄位齊全。
  - Workshop / 角色選擇 input：Workshop 按鈕同角色卡唔重疊、6 張卡同 `BUY` 按鈕幾何合法；真實 `T` 喺角色選擇開 Workshop；冇 shard 按 `1` → deny、唔會開始 run；加 shard 後真實 `1` → 買到 WARDED SOUL（EMBER 12 → 10）、訊息 / flash / `on_meta_purchased`；滑鼠點 `BUY` → EMBER EDGE Lv1；點卡但唔夠 shard → deny；已滿級 → `MAX` 訊息；`T` / `Esc` 關閉；點角色選擇畫面 Workshop 面板打開；`2` 鍵照舊開始 Rapidist（HP 102、dmg 12.48 = 12×1.04）；點角色卡照舊開始 Wanderer；戰鬥中 `T` / `open_workshop()` 無效。
  - F1–F5（全部用 `Input.parse_input_event` 真鍵盤事件）：`F1` → LV 2 + draft + 暫停 + `on_level_up`；draft 中 `F2` 被無視；`F2` → Reactor 打開 + 暫停 + `DEBUG: REACTOR OPENED`，開啟時 `F4` 被無視；`F3` → 清走 2 隻敵人 / spawn queue / 冇擊殺分、+100 清場分、`pending_next = 1`、intermission 後自動入 WAVE 2；冇 active wave 時 `F3` no-op；`F4` → 無敵擋 50 傷（HP 不變），再按恢復正常（10 傷 → HP −10），新 run 自動重設；`F5` → 召喚 brute（HP 259.2 = 108×2.4、DMG 18.2 = 13×1.4、z ≈ −4.6），可重複召喚；暫停中 F 鍵全部無效；角色選擇 / 結算畫面 F 鍵全部無效。
  - 結算畫面 `T` → Workshop 喺結算上面打開、結算入帳嘅 EMBER 可以用嚟買升級、開住 Workshop 時 `R` 被無視、`Esc` 關閉返結算；結算畫面真實 `R` → reload 新 scene、同一角色（piercer）、state playing、wave 0、HP 100（sandbox profile 無永久加成）、`disk_enabled = false`；最後檢查真實 `user://abyss_profile.json` 存在狀態 / mtime / 內容完全無變，臨時測試檔已刪除。
- `tools/playtest.gd --duration=16 --speed=2`：`PLAYTEST_RESULT time=16.0 state=playing hp=100 fired=13 catches=7 misses=3 kills=6 active=3`（Phase 5 最新一次 smoke；證明新敵人 / StageDirector / 新掉落 loop 正常無 error；非完整通關 bot）。
- `tools/input_melee_test.gd`：`INPUT_TEST start_x=0.00 right_x=2.99 left_x=0.84 nova_cd=7.00 moved_right=true moved_left=true nova_ok=true`；`MELEE_TEST hp_before=100 hp_after=94 enemy_dist=0.95 enemy_windup=0.00 took_damage=true`。
- `tools/states.gd`（rendered）：`RESTART_TEST ok=true state=playing wave=0 hp=100`、`PAUSE_RESTART_TEST paused=true ok=true paused_after=false state=playing`；restart 會沿用當前角色；Phase 5 結算頁改版後 `R` 流程照過（`--script` 模式用 in-memory profile，唔會留低 cfg）。
- 正常啟動 smoke（`--quit-after 45`，OpenGL / RTX 5090）：無 script error；啟動後仍然停喺角色選擇畫面，冇自動建立 `user://abyss_profile.json`。
- `tools/qa_phase2_ui.gd`（rendered，OpenGL / RTX 5090）：5 張圖，無 script error（角色選擇、draft、banish mode、live HUD、pause）。
- `tools/qa_phase3_ui.gd`（rendered，OpenGL / RTX 5090）：成功截出 6 張圖（`01_thorncast_ridge`、`02_sporevent_garden`、`03_gloamjelly_split`、`04_boss_phase2`、`05_boss_phase3_ring`、`06_crimson_press`），無 script error；已目視檢查 Thorncast 弓手 + 發光投射物、Sporevent 孢囊 + Sporeling、Gloamjelly 分裂、擴闊舞台 / 鏡頭、Boss Phase II/III 血條 pip + 顏色、Crimson Press 編隊。
- `tools/qa_phase4_ui.gd`（rendered，OpenGL / RTX 5090）：成功截出 5 張圖（`01_fusion_reactor`、`02_reactor_apex_evolved`、`03_reactor_fused_siegebreaker`、`04_reactor_fissioned`、`05_fusion_orbs_live`），無 script error；已目視檢查 Reactor 版面、6 條配方 locked/eligible 狀態、APEX / FUSION slot 卡、Fuse / Fission message 同融合波外觀（額外 FusionRing / 金色 APEX 環；戰鬥 HUD 下方波欄已移除）。
- `tools/qa_phase5_ui.gd`（rendered，OpenGL / RTX 5090）：成功截出 8 張圖，無 script error（輸出資料夾內另有獨立 `qa_profile.json` 示範真實 JSON 儲存）：
  - `01_character_select_profile.png`：角色選擇 3 張卡不變 + 底部 WARDEN PROFILE strip（BEST 014250 / WAVE 06 / RUNS 2 / VICTORIES 1 / 四貨幣 / LIFETIME GOLD / META LEVELS）+ 右下 FORGE WORKSHOP 按鈕（`[T] OPEN` + `NEXT: SCHOLAR LAMP LV 1 READY TO FORGE!`）。
  - `02_workshop_overlay.png`：貨幣 bank（EMBER 9 / FROST 7 / VOID 3 / AETHER 2）、6 張升級卡（WARDED SOUL Lv2、EMBER EDGE Lv2、MAGNET SIGIL Lv1 已鍛造；GILDED PACT / SCHOLAR LAMP / FORTUNE CHARM 未鍛造；`COST` 用顏色顯示夠唔夠、可買 `BUY [n]` / 唔夠 `NEED MORE SHARDS`）、lifetime strip。
  - `03_workshop_purchased.png`：買 GILDED PACT 後 EMBER 9 → 7、FROST 7 → 5、GILDED PACT 變 Lv 1/4、EMBER EDGE 變 `NEED MORE SHARDS`、底部 `GILDED PACT FORGED TO LV 1 // SAVED TO PROFILE`。
  - `04_drops_live.png`：戰鬥中路面見到金幣（金色八邊形硬幣）、三色材料水晶（橙 / 冰藍 / 紫）、綠色回血微粒、XP 寶石；玩家身邊有 `+4 G` / `+1 EMBER` 浮字；新版戰鬥 HUD 只保留左右垂直側欄（左：血量 / XP / LV / AF；右：關卡梯 / 波次 / FOES / TIME），原本右上 `GOLD` / `MATS` / `RELICS` 同底部欄已移除。
  - `05_settlement_victory.png`：VICTORY // RUN SETTLED、FINAL SCORE 015944 + `NEW BEST!` + `BANKED TO PROFILE`、BEST SCORE 015944、8 項 run stats、三色材料 chip（EMBER 4 / FROST 2 / VOID 1）；右邊 PERMANENT REWARDS（+4 / +2 / +1 / +3 AETHER、UNSPENT GOLD 17 → AETHER +3、RUN TOTALS、LIFETIME RUNS 3 / VICTORIES 2 / META LV 6、NEXT FORGE TARGET SCHOLAR LAMP LV 1 + `COST FROST 2 (HAVE 7) VOID 1 (HAVE 4)` + `READY TO FORGE`）；底部 `[R] WALK THE LANE AGAIN` / `[T] FORGE WORKSHOP`。
  - `06_workshop_from_settlement.png`：結算後銀行變 EMBER 11 / FROST 7 / VOID 4 / AETHER 5，多張卡可買。
  - `07_settlement_game_over.png`：DEFEAT // RUN SETTLED、FINAL SCORE 002180、BEST SCORE 014250、Rapidist、+1 / +0 / +2 EMBER / FROST / VOID、+2 AETHER（UNSPENT GOLD 11）、`[R] RELIGHT THE LANTERN` + `[T] FORGE WORKSHOP`。
  - `08_debug_miniboss_invincible.png`：`INVINCIBLE ON` 浮字 + 前方 `DEBUG MINI-BOSS` 強化 Brute（HP 259）已召喚。
- **Web 右下 AIM / FIRE 操控桿**：`tools/test_web_joystick.gd` → **PASS 82 / FAIL 0**（Web layout 垂直側欄精確 rect / 對稱 / 避開左右桿 hit area、左右桿多點觸控獨立、touch 放手保留方向、player 瞄準 / preview / ±72° clamp、滑鼠拖桿、Autofire OFF 按住右桿射擊、deadzone、pause / start_run reset；左 MOVE 桿螢幕點投影本身會偏左、touch MOVE 桿即時封鎖 cursor aim 令 aim 保持向前、手機 emulated mouse motion 唔會解鎖、放手後仍封鎖、右 AIM 桿照常覆寫 / 鎖定、滑鼠拖 MOVE 桿期間與放手後封鎖、真滑鼠移動才恢復 cursor aim、start_run 重設 gate；touch 點 VESPER 卡開始 run 即入 touch aim mode、aim 保持向前，之後第一次拖 MOVE 桿都唔會跳左；滑鼠點卡後 stale cursor 唔會即刻投影入 aim，真滑鼠移動才恢復 cursor aim）；`tools/qa_web_aim_joystick.gd` rendered 3 張圖（idle / 同時拖動 / 左移動右瞄準）已目視檢查；本地 Web export 後用瀏覽器 mouse drag 右桿實測，knob 移動 + 虛線瞄準方向即時跟隨，放開回中，無 console error。
- **戰鬥 HUD 垂直側欄**：`tools/test_combat_hud_layout.gd` → **PASS 45 / FAIL 0**（左 `Rect2(16,116,82,350)` / 右 `Rect2(1182,116,82,350)` 對稱、HP 條 `Rect2(35,146,30,224)` + XP 條 `Rect2(71,146,8,224)`、6 段關卡梯 `Rect2(1194,146+i*22,58,16)`、Boss bar `Rect2(1194,398,58,14)`；側欄與 bars 全部垂直、互不重疊、避開 Web 左右桿 hit area（12px 緩衝）同 caption；`_draw_top_hud` / `_draw_bottom_hud` / `_draw_passive_panel` / `_controls_panel_rect` / `_passive_panel_rect` / `_control_row` 已移除；`_draw_side_hud` / `_draw_player_vital_hud` / `_draw_combat_progress_hud` / `_vbar` 存在；6 個 overlay rect 同 draw func 不變；pickup flashes / floats / banner / reset 介面仍運作）。
- **全戰場移動**：`tools/test_arena_bounds.gd` → **PASS 29 / FAIL 0**（玩家可到 z -12.8 閘門前與 z 6.1 底線、X ±3.95 / 擴闊 ±5.15；敵人全場追擊唔再被舊玩家區 snap、敵人上下邊界、分離保持喺玩家所在另一端、分裂子體 / Boss 召喚 / `spawn_enemy_at` 全場 clamp、頂部拾取 XP 同頂牆瞄準反彈）；`tools/qa_full_arena.gd` rendered 3 張圖已目視檢查（頂部閘門 / 左邊界 / 右下底角）。
- **VESPER 角色替換 + 面向 aim**：`tools/test_vesper_facing.gd` → **PASS 114 / FAIL 0**（見上）；`tools/qa_vesper.gd` rendered 13 張圖（`01_character_select_vesper` VESPER 紫色卡、`02`–`05` 實戰向前 / 右 / 左 / 斜向面向、`06_web_dual_sticks_aim_right` Web 雙桿、`07`–`12` 近鏡後 3/4 / 正後 / 前 3/4 / 右面向 / 左面向 / Nova、`13_rapidist_legacy_rear_3q` 舊 Orbwarden 模型對照）已目視檢查：黑紫長髮挑染、紫角、蝙蝠翼、哥德紫裙荷葉邊、腰後蝴蝶結 + 紫晶、黑襪短靴、黑法杖粉紫寶珠清晰可辨；面向右 / 左時模型確實轉向、CatchRing 保持平放；Rapidist 舊模型 + teal 法杖 / 琥珀燈籠外觀正常；無 script error。
- **戰鬥 HUD 垂直側欄 rendered QA**：`tools/qa_vertical_hud.gd` 10 張圖（`01_gameplay_wave1`、`02_gameplay_low_hp_heal`、`03_gameplay_mid_progress`、`04_gameplay_intermission`、`05_gameplay_boss_phase2`、`06_web_dual_sticks`、`07_pause_overlay`、`08_character_select`、`09_draft_overlay`、`10_reactor_overlay`）已目視檢查：戰鬥畫面下方一整排（Nova / 波欄 / SMALLS / 控制提示）同右上所有面板全部消失，只餘左邊垂直 HP/XP/LV/AF 欄（低血變色 + 回血綠光、垂直 fill）同右邊垂直 WAVE / 6 段關卡梯 / `xx/yy` / FOES 或 NEXT / 關卡標題 / Boss Phase pips + HP bar / TIME；wave 4 中段完成格變暗、當前格亮框 + 菱形；intermission 顯示 `NEXT 2.3S`；Boss Phase II 顯示 2/3 pips + 57% HP；Web 雙桿保留且唔遮側欄；pause / select / draft / reactor overlay 正常運作，無 script error。
- Headless `--import` 無 parse error；垂直 HUD 改動後全部 gates 通過：`test_phase1..5`（**46 / 166 / 116 / 130 / 217**）、`test_web_joystick`（**82**）、`test_combat_hud_layout`（**45**）、`test_arena_bounds`（**29**）、`test_vesper_facing`（**114**），加 `input_melee_test`、`playtest.gd --duration=16 --speed=2` 全部重跑通過（共 945 checks，0 fail）。
- **VESPER live 部署驗證**：`main` `a0a0f35` push → `gh-pages` `dfb2ebc`；export `index.pck` 441,000 bytes（SHA256 `DD13E3BC444A6305877C67BA9EED90706AE35B6F94979A6039EDB665A29EA099`），`index.html` GODOT_CONFIG 更新為 `index.pck: 441000`；live 線上檔案 bytes / SHA256 與本地 export 一致。Chrome headless WebGL 2 開 live URL：角色選擇見到 VESPER 紫色卡、點第一個角色卡後開始遊戲（VESPER + 單一 Serrated + Web 雙桿 HUD）、按住右下 AIM 桿右拖令虛線瞄準轉右，console 無 exception（只有 Chrome ReadPixels 效能 warning）。
- **本地 Web export 修正驗證（未部署）**：`index.pck` 441,544 bytes（SHA256 `8B7F1EF9026234E9BE93E219DF88DA2042B9883B4742C7BA5066D64227C1ECFF`）；Chrome headless WebGL 2 本地伺服器實測（手機 touch 流程 `mobile:true`）：① 只用 touch 點 VESPER 卡開始 run，金色瞄準線保持向前（唔會被 card tap emulated mouse 拉向左）；② 只用觸控拖左 MOVE 桿向上移動，瞄準線保持向前、唔再跳左（修正前 live build 同一個操作會即刻指向 −72° 左邊）；③ 放手後仍保持向前；④ 拖右 AIM 桿向右，瞄準線正常轉右；⑤ 反射路徑青綠色虛線已消失；桌面 mouse 流程（游標放正前方、touch 拖 MOVE 桿）同樣保持向前；兩者 console 均無 exception。
- 未做完整 6 分鐘 / 全波自動 bot 通關（依照要求只用 targeted tests + 輕量 smoke）。

## 未完成 / 已知限制（Phase 5 之後）

- **已部署**：Phase 1–5 + VESPER 角色替換 + 面向瞄準方向 + Web 雙操控桿 + 全戰場移動已 commit / push 到 `main`（`a0a0f35`）；GitHub Pages build 已由 `gh-pages` commit `dfb2ebc` 部署，live URL 已確認更新（`index.pck` 441,000 bytes，SHA256 `DD13E3BC444A6305877C67BA9EED90706AE35B6F94979A6039EDB665A29EA099`；瀏覽器實測角色選擇 VESPER 卡、開始遊戲、拖動右下 AIM / FIRE 桿轉向、拖動左下 MOVE 桿可由底部一路行到閘門頂部，無 console exception）。
- Profile 係單一本地 JSON（`user://abyss_profile.json`）：未有雲端同步、多存檔位、匯出 / 匯入或者重置存檔 UI。`--script` 工具預設用 in-memory sandbox profile；正常啟動或 `-- --profile=<path>` 先會讀寫磁碟。
- 只有 victory / game over 會結算入帳；暫停選單或戰鬥中按 `R` 重開 = 放棄今局（唔會入帳、唔計 runs）。結算後冇「復活」或返回角色選擇嘅專用按鈕（`R` 直接同角色重開，或關遊戲）。
- 金幣只係局內貨幣（draft reroll / skip 用）；未用完嘅 gold 完局每 5 轉 1 aether，未有金幣商店。所有敵人 / 關卡 / 掉落 / 升級 / 結算文案改動要同時更新 `combat_data.gd` 對應表同 gate tests。
- Workshop 冇退款 / 重置 / 確認步驟：一買即扣款、升級、儲存並 emit `on_meta_purchased`。`history` 只保留最近 12 局；lifetime 數字只累加唔會倒扣。
- 舊 `user://abyss_ballade.cfg` 仍然會喺正常模式寫入（只係 legacy best；刪咗佢唔會清 JSON profile best）。
- `Enemy.take_damage(amount, ...)` / `CombatScene.damage_player(amount, ...)` 只保留作舊工具向後兼容 wrapper；實際戰鬥（敵人近戰、投射物、Nova Ward、Phase 5 測試）已全部經 `DamageInfo` + `CombatEvents`。
- Web 右下 AIM / FIRE 操控桿已 commit / push 並部署（部署時 headless gate 43/43、rendered QA、本地及 live Web build 瀏覽器實測）。觸控放手後會保留最後瞄準方向；本地最新修正再封鎖 MOVE 桿／觸控時嘅 cursor aim，避免移動時瞄準跳左（gate 現為 82/82 + `test_combat_hud_layout` 45/45，待部署）。未有用戶自訂 joystick 大小 / 位置 / 靈敏度設定。角色選擇、Workshop、draft、結算頁已支援觸控點擊，但 `T` / `R` / `F1`–`F5` 係鍵盤快捷鍵（Web 上 Workshop 可用點擊打開，結算 `R` 重開需要鍵盤）。

## 真 3D VESPER（預設）＋ F6 ↔ 2D v2 cutout

- 第一個角色 VESPER（內部 id 仍為 `wanderer`）**預設使用新真 3D 模型**：純 Blender 原創程序建模、43 骨 `Skeleton3D`、10 個獨立蒙皮部件（Head／Hair／Horns／Body／Dress／Sleeves／Legs／Boots／Wings／Staff）、11 種材質、全部頂點帶 authored vertex colour 多層上色；**唔使用任何 AI image-to-3D mesh／貼圖**（商業授權見 `docs/reference/demon_girl_3d_license_audit.md`）。
- **HD／Web 雙 LOD**：Desktop 用 `vesper3d_hd.glb`（91,206 tris、3.27 MB）；Web build 自動用 `vesper3d_web.glb`（27,163 tris、1.19 MB；同一 43 骨骨架＋4 段動畫＋cel 材質；由 Decimate collapse 生成，仍保留 vertex colours 與 weights）。
- **逐束髮片＋髮絲細節**：頭髮已由圓管 lock 改為 **77 條獨立 lens-section 髮片／髮絲**（後髮底層 13 片＋overlay 10 片＋紫粉內層 7 束＋左右側髮各 5 片＋瀏海 13 片＋瀏海微束 5 條＋split-tip 分叉 15 條＋flyaway 細絲 8 條）；每片外側有脊線／溝槽、尖薄邊、微凹內側，逐片扭轉；色帶含 grooves 墨線、脊線高光、頭頂 hightlight blobs、紫粉下部與 tips；cel shader 加 `hair_sheen`（M_Hair）angel-ring 髮絲高光帶。
- **動畫**：`idle`（2.4s loop：呼吸、翼慢開合、髮／裙／帶微擺、orb 脈動）、`run`（0.667s loop、4-phase 跑步：左右腿前後擺動＋屈膝＋抬腳、hips 彈跳、前傾、扭腰、左臂擺動、右臂持杖、翼後掠、髮裙向後）、`cast`（0.9s：舉杖前推、翼張開、orb 放大＋光增強）、`hit`（0.5s：後仰、髮裙甩動、orb 縮暗）；由 Player 移動狀態／`cast_nova()`／`apply_damage()` 觸發，0.14s crossfade。
- **Godot cel 效果**：`shaders/vesper3d_cel.gdshader`（view-space 固定三燈 3 段 toon、rim light、toon specular、emissive、per-material 色相保留 highlight roll-off，Forward+／Compatibility 通用；相容題圖 scene 的 Filmic tonemap＋glow 唔會爆白）＋ `shaders/vesper3d_outline.gdshader`（inverted hull `next_pass`）；`scripts/combat/vesper3d/vesper3d_model.gd` 負責載入 GLB、換材質、orb `OmniLight3D`＋additive billboard glow、動畫狀態機、LOD 選擇。
- **F6**：新真 3D ↔ 2D v2 cutout 即時切換（HUD toast「3D 高精度模式」／「2D 拆骨模式」）；每次開遊戲預設 3D。原本 procedural 3D VESPER 仍保留喺 tree 作 fallback（parked y=-1000；只有 GLB 缺失時自動顯示）。Rapidist／Piercer 照舊 legacy Orbwarden 3D；F1–F5、F7–F9、移動、碰撞、射速、球速、Nova 數值、aim clamp ±72° 全不變。
- **主要檔案**：
  - 生成器：`tools/blender/vesper3d/`（`build.py`、`config.py`、`core.py`、`parts_head.py`、`parts_body.py`、`parts_dress.py`、`parts_props.py`、`rig.py`、`preview.py`）
  - 執行期 GLB＋stats：`assets/characters/demon_girl/vesper3d/`（`vesper3d_hd.glb`、`vesper3d_web.glb`、`build_stats.json`）
  - Godot：`scripts/combat/vesper3d/vesper3d_model.gd`、`shaders/vesper3d_cel.gdshader`、`shaders/vesper3d_outline.gdshader`、`scripts/combat/player.gd`（3D 預設＋F6）、`scripts/combat/combat_scene.gd`（F6 toast）
  - 3D 參考：`docs/reference/demon_girl_turnaround_3d_ref.png`（用戶第二張六格 sheet，只作設計參考）＋ `assets/characters/demon_girl/turnaround_3d_ref/`
  - QA 截圖（34 張＋6 總表＋`qa_meta.json`）：`docs/renders/demon_girl/vesper3d/`；Blender 回合／近鏡／動畫 frame：`docs/renders/demon_girl/phase_3d/{hd,web}/`
  - 完整報告：`docs/reference/demon_girl_3d_report.md`；Phase 0 授權：`docs/reference/demon_girl_3d_license_audit.md`；規格：`docs/reference/demon_girl_3d_spec.md`
- **Gate**：`tools/test_vesper3d.gd`（headless，243 checks）＋ `tools/test_cutout_2d.gd`（323 checks，已更新為新 F6 語意）
- **Rendered QA**：`tools/qa_vesper3d.gd`（34 張截圖＋3D HD／3D Web／2D v2 frame time 對比）
- **效能實測**（1280×720、180 frames）：3D HD 3.28 ms（305.1 FPS）、3D Web 3.23 ms（309.6 FPS）、2D v2 3.50 ms（286.1 FPS）
- **Web export**：`--export-release "Web"` 成功（`index.pck` 38.0 MB，含 `vesper3d_web`、`vesper3d_hd`、`vesper3d_cel`、`hair_sheen`）；未部署、未覆蓋 `build/web`。

```powershell
# 重建 3D GLB（HD + Web）
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup --python tools\blender\vesper3d\build.py -- --quality both --export --render --anim
# Gates
godot --headless --path . --script res://tools/test_vesper3d.gd
godot --headless --path . --script res://tools/test_cutout_2d.gd
# Rendered QA
godot --path . --resolution 1280x720 --script res://tools/qa_vesper3d.gd -- <output_dir>
```

## 3D 場景重製 + 漸進式戰鬥氣氛 / VFX（報告：`docs/reference/scene_atmosphere_report.md`）

- **模型庫**：新 `scripts/combat/arena_kit.gd`（SurfaceTool、vertex colour、零外部模型）— 7 套 tile 主題色盤（Garden／Forge／Astral／Bone／Crystal／Royal／Fungal）、倒角方塊、凹槽柱、分段拱門、多面水晶／簇、多層屋頂、符文石碑、地台浮雕、崖壁地層板、遠景塔樓；5 個新 Hero Landmark（太陽祭壇、大拱門、守衛巨像、水晶管風琴、符文鍛爐、巨型菌樹）＋舊 7 個 hero 換主題色。
- **Scroll arena**：7 tiles 不變（spacing／wrap／pivots／背景 7 clusters／FloorWing 全部保留）；每 tile 加 `FloorInlays`、每 flank 加 `CliffFacade`、`CurbBalustrade`、`SideBatch` 新 hero＋主題色道具（火盆／凹槽柱／旗杆／雙層旗）、遠景 `FarCitadel`、`GateSealKit`、`ObstacleKit` 路面障礙；`FixedArena` 加 `FixedFloorInlays`／`FixedCurbBalustrade`／`FixedPropKit` 同暖色材質。
- **漸進氣氛**：`RunAtmosphere`（`scripts/combat/run_atmosphere.gd`）＋ `shaders/run_sky.gdshader`（天空漸層／日月／雲／星／星雲／極光）＋ HUD vignette `depth`；跟 `combat.elapsed` 約 8 分鐘由 **破曉暖金** → 金午 → 玫瑰暮色 → 藍昏 → 星夜深淵（Boss warning／segment 再加 depth）；太陽角度／色溫、ambient、霧、glow、曝光、飽和度、火盆／水晶燈、螢火／花瓣粒子全部聯動。只影響視覺，reset／draft pause／victory hold 全部處理。
- **測試**：`tools/test_scene_atmosphere.gd` 40/0；全套 gates 通過（scroll_mode 306/0、scroll_sides 16/0、telephoto 12/0、phase1–5 等）。
- **QA 圖**：`docs/renders/scene_redesign/` — `sheet_overview.png`、`sheet_scroll_variants_dawn.png`、`sheet_timeline_dawn_to_abyss.png`、`16_gameplay_readability_abyss.png`；`tools/qa_scene_redesign.gd`。

## 敵人多邊形底座 + 瞄準預覽反彈 + 玩家體型 -30%（報告：`docs/reference/enemy_base_polygon_report.md`）

- **敵人底座**：11 種敵人全部有獨一無二嘅凸多邊形地面底座（`base_shape` / `base_size`，共 64 條反彈邊）：
  - mireling pentagon 1.50×1.20、skitter triangle 1.00×1.02、brute octagon 2.50×1.55、thorncast diamond 1.55×1.60、gloamjelly heptagon 2.30×1.55、motejelly trapezoid 0.92×0.88、sporevent nonagon 3.40×1.55、sporeling hexagon 1.05×1.05、gravemaw decagon 5.20×3.60、bog_tyrant rect 3.20×2.00、thorn_oracle kite 3.60×2.30（世界單位）。
  - `scripts/combat/hit_shape.gd` 新增 convex 形狀 trapezoid / kite / pentagon / heptagon / nonagon / decagon、`local_polygon` 包圍盒語意、`edge_normals`、`sweep_circle_vs_polygon`；`combat_data.gd` + `enemy_definition.gd` 用 `base_shape` / `base_size` 取代 legacy hit 欄位。
  - 視覺：`scripts/combat/enemy_base_visual.gd`（`PixelArt.polygon_plate` / `polygon_ring`）喺 enemy root 直接子節點 `BasePolygon` 畫 6 層地面底座（fill、inset、inset ring、深色外框、accent rim、頂點菱形 pips），外框**精確等於碰撞多邊形**；有脈動 / windup / 受擊白閃 / spawn pop / boss 相位色 / pool / 死亡狀態。
  - 碰撞：`ball.gd` 改用 `HitShape.circle_vs_polygon(..., e.base_polygon_local)`（原本只撞 footprint 長方形）；反彈公式、cooldown、sub-step、footprint 排位 / lane clamp / `hit_half_extents` 全部不變 → 波會按斜邊真實偏折，footprint 角落唔再無形反彈。
  - 瞄準預覽：`ball_pool.gd::build_aim_preview` 加入敵人底座 swept-circle 反彈（牆 + 敵人最早碰撞），`hud.gd` 畫出反射後續虛線（較淡）＋ bounce 菱形標記；dead 敵人忽略。
- **玩家體型 -30%（純視覺）**：`player.gd` 新增 `PLAYER_VISUAL_SCALE := 0.70`；`CUTOUT_WORLD_HEIGHT = 3.90×0.7 = 2.73`（2.5D Rigby2D 預設 + v2 cutout）、`BASE_PIVOT_SCALE = 1.08×0.7 = 0.756`（3D 模型）、地面影 / 光 anchor / 塵埃同步縮；`catch_radius` 保持 1.32、aim origin / 移動 / 數值全部不變。
- **測試**：`tools/test_enemy_base_polygon.gd` 32/0（11 形狀幾何、每邊 contact/sweep、11 底座 runtime 視覺、真實波 64 條邊反彈、高速不穿透、預覽反彈）、`tools/test_player_visual_scale.gd` 24/0；`qa_phasef_bounce.gd` 64/64；`test_scroll_mode` 第 19 節改為 polygon 邊反彈；`test_enemy_poly_visual` 65/0。
- **QA 圖**：`docs/renders/demon_girl/enemy_base/` — `sheet_base_shapes.png`（11 底座 annotated）、`sheet_ingame.png`（lineup / 預覽 facet 反彈 / 玩家縮細 / GRAVEMAW 底座）、`07_base_shapes_topdown.png` 等；`tools/qa_enemy_base.gd`。

## 2.5D 方向式骨架 Rig（Phase P0–P1.5 完成：**5 方向** final + 2048² 對位 frames）

- 方向：**Godot 原生免費 2D 骨架**（`Skeleton2D`／`Bone2D`／`Polygon2D` mesh 權重／`SkeletonModification2D` IK+Jiggle）＋ **5 方向**（**-72 / -48 / 0 / +48 / +72**，每 24–48°；原 7 方向嘅 ±24 經 Qwen 重繪後同 ±48 視覺重複 → 棄用，留檔唔入 rig）＋ 2D 插畫分層切件，目標商業 2D 動作遊戲水準；3D GLB 保留作 F6 對比。
- **Phase P0/P1 已完成**：
  - 用現有 3D VESPER rig 出齊 7 方向 2048×2048 導航模板（flat 色、normal、depth、線稿、13 個 solo 部件 RGBA pass、43 骨 2D 錨點 manifest）→ `build/rig25d/templates/`。
  - 本地 ComfyUI **Qwen-Image-Edit-2511** 重繪：v1 prompt 會轉正面（棄用）；v2「鎖死背面」prompt 跑 7 方向，5 個 OK；`p48` 雙 orb／`p72` 右轉唔夠 → v3 專用 prompt 修正。
  - 逐層重繪測試（aim_0 Hair／Dress／Staff）：畫質達標、solo pass 遮住位完整；但 AI 會重新設計輪廓，量產前要再加 silhouette 鎖／對位。
- **Phase P1.5（統一修正＋對位＋方向精簡）已完成**：
  - 舊 `aim_0` 係短髮細翼版、`p48/p72` 底部裁切 → v4 多參考失控、v5 照抄 m24 側面（棄用）；**v6 成功**：`aim_0` 用原畫正背格單圖 polish（裁黑邊補白）、`p48/p72` 用 padded outpaint 補齊靴底／杖尖。
  - `normalize_finals.py`：去背 RGBA → 以「頭頂→靴底高度 1700px、top y=200、靴帶中線」對位到 2048² 模板座標（manifest 43 骨錨點同一座標系）。
  - **方向精簡 7→5**：正式方向 `aim_m72, aim_m48, aim_0, aim_p48, aim_p72`（角度 -72/-48/0/+48/+72）；狀態機 bin 邊界 **-60 / -24 / +24 / +60**、hysteresis **3°**、上半身 lean ±12° 補償中點殘餘角（aim ±24° → 0° sprite + lean ±12°）。
  - **法杖統一（P1.6）**：建 canonical 法杖（`canon/staff_ref.png`：新月爪＋粉紅 orb＋寶石＋尖尾）→ 每方向 Qwen masked inpaint 移除舊杖（`--mask`；m48 彎曲高杖要 v3 遮罩）→ `unify_props.py staff-comp` 沿舊軸線合成（杖尖錨定舊杖尖、長度 0.8×3D guide 杖長、手指保留在杖前）→ 5 方向法杖同一設計、貼地比例一致。
  - **大小平衡**：Qwen 原始 final framing 差 17% → `normalize_finals.py`（來源 `unify/staffed`）以 horn-top→sole landmark 對齊 + **size-balance k**（head_width/body_height 相對比例，±3%）→ `build/rig25d/frames5/`：body height **1687–1712px**、head width **632–641px**、sole y 全 **1900**。
  - **翼統一（P1.6）**：全圖 Qwen edit 失敗；改用 masked inpaint 局部重畫翼區（`masks/<view>_wings_redraw.png` + `canon/wings_ref.png` 設計參考）→ 遮罩外 ≤0.03% 改變；m48 翼色／指骨邊統一為深紫＋洋紅；aim_0／p48／p72 微調；m72 翼仍偏粉紅（未完全一致）。最終 1024 圖：`build/rig25d/unify/staffed_final/`。QA：`docs/renders/demon_girl/rig25d/unify/sheet_staff_unify_compare.png`、`sheet_wings_inpaint_compare.png`。
- **P2a Godot 原生 2.5D rig（`VesperRig25D`）已完成**：
  - `scripts/combat/rig25d/vesper_rig25d.gd`（`class_name VesperRig25D extends Node2D`）：載入 `assets/characters/demon_girl/rig25d/frames/` 5 張 2048² frame＋`rig25d_manifest.json`（per-view orb 中心／半徑、feet center、sole y、key angle）；單一可見 view、方向狀態機（boundaries -60/-24/+24/+60、3° hysteresis、`view_changed` signal）、residual lean（±12° clamp、×0.55 繞腳 pivot）、procedural **idle / run / cast / hit**、additive orb glow 錨定每方向 orb、hit 白閃光 shader overlay；API 鏡像舊 `DemonGirlCutoutRig`（`set_aim_deg / set_motion / play_cast / play_hit / force_animation / reset_state / get_*`）。
  - 測試：`tools/test_rig25d.gd` → **92 pass / 0 fail**（`godot --headless --path . --script res://tools/test_rig25d.gd`）。
  - QA 渲染：`tools/qa_rig25d.gd`（非 headless 行）→ 11 張 512² PNG 喺 `docs/renders/demon_girl/rig25d/qa/`＋總表 `sheet_rig25d_qa.png`（5 方向 idle、lean×2、run、cast、hit×2）。
  - 資產工具：`tools/rig25d/build_rig25d_assets.py`（frames5 → Godot assets + manifest）。
- **P2b Rigby2D 2.5D rig（已完成 5 方向 + Desktop runtime + Web flipbook bake）**：
  - Addon `addons/rigby2d/`（Rigby2D 0.6.2 Godot runtime，GDExtension；Godot 4.8 實測 OK）；CLI 喺 temp（node `rigby`）。
  - 5 方向分層（`tools/rigby25d/split_layers.py`）：`wing_l, wing_r, leg_l, leg_r, body, hair, horns, staff`（8 層）；`build_rigby_rig.py` 自動 pivot + atlas + skeleton JSON → `rigby convert`；`anim_vesper25d.py`（`rigby run`）建 `idle/run/cast/hit` 4 clips；export → `assets/characters/demon_girl/rigby25d/<view>/`；manifest `rigby25d_manifest.json`。
  - **Desktop wrapper** `scripts/combat/rigby25d/vesper_rigby25d.gd`（`VesperRigby25D`）：5 個 `RigbySkeleton2D`、單一可見、方向狀態機（-60/-24/+24/+60、3° hysteresis）、lean（±12×0.55）、orb glow（additive、cast boost）、hit tint、cast/hit override；API 同 `VesperRig25D` 一致。`tools/test_rigby25d.gd` → **103 pass / 0 fail**；QA `docs/renders/demon_girl/rig25d/rigby_qa/sheet_rigby25d_qa.png`（11 張）。
  - **Web flipbook bake**：`tools/bake_rigby25d_frames.gd` 逐幀截 180 幀（idle 10 / run 10 / cast 10 / hit 6 × 5 dirs）→ `tools/rigby25d/pack_web_frames.py` → 256² tiles 3 張 2048² sheet（**8.65 MB**）＋ `web_frames.json` → `assets/characters/demon_girl/rigby25d/web/`；**Web player** `scripts/combat/rigby25d/vesper_web25d.gd`（`VesperWeb25D`，純 GDScript，同 API）；`tools/test_web25d.gd` → **53 pass / 0 fail**；QA `docs/renders/demon_girl/rig25d/web_qa/sheet_web25d_qa.png`。
  - **分層瑕疵修復**：`tools/rigby25d/refine_layers.py` — hair hole／散髮絲 cleanup＋underlap 補底（wings 18 / legs 46 / body 26 / hair 14 px，3×3 鄰居顏色傳播填色；rest composite 0.00% 差異）→ 重砌 5 rig → anim → export → re-bake 180 幀 → pack（8.38 MB）；QA 新 sheet 唔再見 cast/run 白洞 ghost。
  - **Player 整合＋預設 flip（已完成）**：`player.gd` 預設 `rig25d_enabled = true`、`cutout_2d_enabled = true` → **VESPER 預設＝2.5D Rigby2D rig**（桌面 `VesperRigby25D`／`OS.has_feature("web")` → `VesperWeb25D`，`_ready` 建 512² SubViewport + billboard Sprite3D）；**F6 = 3D ↔ 2.5D**；舊 v2 cutout 留 `set_rig25d_enabled(false)` fallback；aim/motion/cast/hit/reset 全部 route；`tools/test_player_rig25d.gd` → **58 pass / 0 fail**；舊 gates 加 `set_rig25d_enabled(false)` 後全過：cutout_2d 323/0、vesper3d 243/0、vesper_facing 114/0、phase1–5 46/166/137/130/219、arena 30/0、web_joystick 82/0、combat_hud_layout 46/0、enemy_no_knockback 22/0、speed_controls 60/0、stage_director 130/0、telephoto_camera 12/0、input_melee exit 0；實機 QA `docs/renders/demon_girl/rig25d/rigby_qa/player_default_combat.png`。
- 工具：`tools/rig25d/...`（見上）＋ `tools/rigby25d/{split_layers,build_rigby_rig,anim_vesper25d,build_rigby25d_assets,pack_web_frames}.py`；Godot：`scripts/combat/rig25d/vesper_rig25d.gd`、`scripts/combat/rigby25d/{vesper_rigby25d,vesper_web25d}.gd`、`tools/{test_rig25d,qa_rig25d,test_rigby25d,qa_rigby25d,test_web25d,qa_web25d,test_player_rig25d,bake_rigby25d_frames}.gd`。
- QA 圖：`docs/renders/demon_girl/rig25d/{templates,restyle,frames5,unify,qa,rigby,rigby_qa,web_qa}/`；報告：`docs/reference/demon_girl_rig25d_report.md`。
- 未完成（P2 剩餘）：Web export 實測、m72 翼色、atlas 記憶體／perf 收尾（分層 underlap 已完成）。

## 2D 拆骨 VESPER v2（F6 備用；報告：`docs/reference/demon_girl_2d_report.md`）

- 2D v2 現在係 **F6 備用模式**（唔再係預設）：五個後視方向 view（bin keys **-72°、-40°、0°、+40°、+72°**）＋ `front` 正面參考，全部由同一張 Nano Banana 3 sheet（`docs/reference/demon_girl_turnaround_sheet.png`）切出。
- **同一時間只顯示一個方向 view**（threshold -56/-20/+20/+56、3° hysteresis、冇 crossfade、冇 whole-rig pivot 旋轉），所以冇殘影；五個方向都有獨立 rigid 左右腳 cutout 圖層（`leg_left` / `leg_right` Bone2D 下），`run` 時交替擺動；另有 `cast`、`hit`。
- 主要檔案：`scripts/combat/cutout/demon_girl_view_rig.gd`、`demon_girl_cutout_rig.gd`、`assets/characters/demon_girl/parts/views/`、`tools/cutout/build_demon_girl_v2_rig.py`；舊 QA 圖在 `docs/renders/demon_girl/cutout/`。
- v1 Qwen 生成流程／候選保留作歷史：`tools/comfyui/workflows/demon_girl_directions.json`、`assets/characters/demon_girl/directions/`、`parts/front_set/`（唔再用於遊戲）。
