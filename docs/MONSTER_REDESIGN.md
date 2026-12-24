# 怪物重設計 — Phase A 檢查、Phase E 最終素材、Phase F Godot 整合（完成）

- 日期：2026-12-25
- 狀態：**Phase A 規格已確認；Phase E 44 張候選＋11 張最終透明 sprite 已完成；Phase F Godot 整合、grid 生成、矩形碰撞、精英 overlay、死亡 FX、QA 及全套測試已完成。** 未 commit／push／deploy。
- 最終揀圖：因用戶只回覆 `start`，Phase F 暫用「最適合 85% 闊 fit」的推薦選擇（`docs/renders/monster_redesign/final/final_picks.json`）：mireling 4、skitter 1、sporeling 4、brute 2、thorncast 2、gloamjelly 1、motejelly 1、sporevent 1、bog_tyrant 1、thorn_oracle 1、gravemaw 1。
- 已確認：格仔優先（1024² M 矮闊 chibi）、固定 tile + 欄數隨場地增加（7/8/9 欄）、HP 按 class 重算、普通／精英不顯示血條；其餘建議（S 底座、迷你 Boss 3×2/4×2、3×1 三頭 SPOREVENT、`spawn_weight` 基礎＋Stage override、捲動前後排隊）照案。
- 範圍：現有全部怪物（11 個身份）＋精英修飾詞。
- 只借用 BALL x PIT 的**尺寸等級、格仔佔位、隊形預留、形狀語言**；不挪用其怪物造型、名字、素材、配色或輪廓。
- 保留：怪物 ID、物種、身份、技能、攻擊模式、Boss 階段、掉落、分數、生成流程、三人角色。

---

## 0. 結論摘要

1. 現時有 **11 個怪物身份**：
   - `ENEMY_DEFS` 9 個：8 隻普通怪（MIRELING、SKITTER、STONEBRUTE、THORNCAST、GLOAMJELLY、MOTEJELLY、SPOREVENT、SPORELING）＋最終 Boss GRAVEMAW。
   - `MINIBOSS_DEFS` 2 個：BOG TYRANT、THORN ORACLE。
2. 現時全部怪物都是 `enemy.gd` 內**程式生成的低多邊形 3D 棱柱模型**，並非圖片素材。`assets/` 內沒有怪物 PNG。
3. 建議新尺寸分佈：

| 等級 | 怪物 |
|---|---|
| S | SKITTER、SPORELING、MOTEJELLY |
| M | MIRELING、THORNCAST |
| L | STONEBRUTE、GLOAMJELLY |
| XL | SPOREVENT |
| XXL | （現時無） |
| MINIBOSS | BOG TYRANT、THORN ORACLE |
| BOSS | GRAVEMAW |

4. 固定一格 = **1.8857u**（Stage 1 通道 13.2u ÷ 7）。場地擴闊時 tile 不變、格數增加：Stage 1 / 2 / 3 = **7 / 8 / 9 欄**，置中後左右餘邊 = 0 / 0.377u / 0.754u。
5. 現時玩家 VESPER 的可視高度 = **3.90u**。已確認採用「格仔優先」（見第 3.2 節）：M 怪佔 1×1 格、1024×1024 矮闊 chibi，視覺高度約玩家 0.5–0.6 倍，放寬原本 0.95–1.15 倍高度規則。
6. 普通怪／精英**不顯示血條**；沿用攻擊 `!` 提示與 Boss 右側欄血條，不改 HUD UI 位置。

---

## 1. 現有怪物檢查（Phase A.1）

### 1.1 現有場地與尺度基準

| 項目 | 現值 | 來源 |
|---|---|---|
| 通道半闊（Stage 1） | 6.6u | `CombatData.BASE_LANE_HALF_WIDTH` |
| 通道全闊（Stage 1 / 2 / 3） | 13.2u / 15.84u / 18.48u | ×1.00 / 1.20 / 1.40 |
| 玩家 VESPER 可視高度 | 3.90u（448px 內容、512×512 cutout） | `player.gd` |
| 敵人 Z 區間 | -14.10u ～ 6.60u | `CombatData.ENEMY_ZONE_*` |
| 普通生成 Z | -14.35u | `RUN_TUNING.spawn_z` |
| Boss 入場 Z | -13.60u | `RUN_TUNING.boss_spawn_z` |
| 現時碰撞 | 2D XZ：圓形或上一輪加入的凸多邊形 | `hit_shape.gd`、`ball.gd` |
| 現時普通怪 3D 地板輪廓線 | 有，顏色跟 `accent_color` | `enemy.gd._build_floor_outline()` |

> 現時 `radius` / `height` / `scale` 是 legacy 資料：`radius` 用於生成、分離、技能命中；`height` 是 `bar_height` / 提示位置；真正碰撞由 `hit_shape` / `hit_size` 決定。新系統會改為由 `footprint_tiles` 自動換算。

### 1.2 全部怪物一覽

| ID / 名稱 | 現時定位 | 現有模型（程式生成） | 現有大小 / 碰撞 | 現時 HP | 出現方式 |
|---|---|---|---|---|---|
| `mireling` / MIRELING | 普通近戰（基礎怪；tag `swarm`） | 綠色長方形棱柱、頂面大眼、肉瘤、耳角 | r 0.72；h 2.15；scale 1.20；rect 1.20×0.90 | 34 | Stage 1/2/3：62 / 26 / 16 |
| `skitter` / SKITTER | 細怪群（快速近戰） | 洋紅三角形棱柱（尖角向 +Z）、背棘 | r 0.58；h 2.70；scale 1.12；triangle 1.10×1.14 | 22 | Stage 2/3：20 / 16 |
| `brute` / STONEBRUTE | 重裝坦克（heavy） | 紫藍大正方形棱柱、琥珀核心、角柱 | r 0.90；h 3.15；scale 1.10；rect 1.64×1.64 | 108 | Stage 2/3：7 / 8 |
| `thorncast` / THORNCAST | 遠程 | 橄欖綠菱形棱柱、箭頭／弓紋 | r 0.64；h 2.45；scale 1.16；diamond 1.38×1.38 | 44 | Stage 1/2/3：16 / 16 / 14 |
| `gloamjelly` / GLOAMJELLY | 分裂怪（大型） | 青藍圓形棱柱、發光核、氣泡 | r 0.82；h 2.10；scale 1.22；circle（r 0.82） | 88 | Stage 2/3：14 / 12 |
| `motejelly` / MOTEJELLY | 分裂子體／細怪群 | 小青藍圓形棱柱 | r 0.52；h 1.45；scale 1.00；circle（r 0.52） | 34 | 只由 GLOAMJELLY 死亡分裂 |
| `sporevent` / SPOREVENT | 圖騰堡壘／生成者 | 紫色直長方棱柱、中央噴口、四角孢子柱 | r 0.95；h 2.85；scale 1.25；rect 1.46×1.86 | 122 | Stage 2/3：5 / 6 |
| `sporeling` / SPORELING | 細怪群（被召喚） | 橙色小六邊形棱柱、斑點 | r 0.45；h 1.35；scale 1.05；hexagon 0.96×0.96 | 18 | Stage 1/2/3：22 / 12 / 10；亦由 SPOREVENT 召喚 |
| `bog_tyrant` / BOG TYRANT | 迷你 Boss（重裝型） | 重用 brute 模型（綠色、Boss 尖塔） | r 0.90；h 3.15；scale 1.10；rect 1.64×1.64 | 440 | Stage 1 段落 Boss（自訂 mini-boss，不乘 Stage HP 倍率） |
| `thorn_oracle` / THORN ORACLE | 迷你 Boss（法師／遠程型） | 重用 thorncast 模型（青色、Boss 方尖碑） | r 0.64；h 2.45；scale 1.16；diamond 1.38×1.38 | 640 | Stage 2 段落 Boss（自訂 mini-boss，不乘 Stage HP 倍率） |
| `gravemaw` / GRAVEMAW | 最終 Boss | 深紫八邊形棱柱、骨面具、洋紅核心、水晶冠 | r 1.18；h 4.85；scale 1.05；octagon 2.60×2.60 | 490（Stage 3 ×2.4 = 1176） | Stage 3 段落 Boss |

### 1.3 逐隻怪物詳細檢查

#### 1.3.1 MIRELING
- **角色定位**：基礎近戰、前期主力填充怪；雖然 tag 有 `swarm`，但 HP 34 是現時事實上的 M 基準。
- **現有模型／圖片**：無 bitmap；`_build_mireling()` 產生綠色長方棱柱，頂面有琥珀色大眼、牙齒、肉瘤、耳角；腳下有一圈黃色地板輪廓。
- **現有大小／碰撞**：radius 0.72、height 2.15、scale 1.20；碰撞 rect 1.20×0.90。
- **血量**：34；score 10、XP 4。
- **移動**：速度 1.12；fixed mode 追向玩家；scroll mode 保持 X 欄位直線向下（+Z），速度受 slow / stage speed multiplier 影響。
- **攻擊**：近戰；windup 0.34s 後若玩家仍在 1.42+0.42 範圍內命中，傷害 6，間隔 1.15s；會顯示紅圈及 `!` 預示。

#### 1.3.2 SKITTER
- **角色定位**：快速近戰、細怪群衝鋒手。
- **現有模型／圖片**：洋紅色三角形棱柱（尖角向玩家／+Z）、背棘、斜眼。
- **現有大小／碰撞**：radius 0.58、height 2.70、scale 1.12；碰撞 triangle 1.10×1.14（斜邊會令波轉向）。
- **血量**：22；score 12、XP 5。
- **移動**：速度 1.85（現時最快）；fixed mode 追擊玩家；scroll mode 直線向下。
- **攻擊**：近戰；windup 0.24s、範圍 1.30（+0.42）、傷害 5、間隔 0.90s。

#### 1.3.3 STONEBRUTE
- **角色定位**：重裝坦克、大型近戰。
- **現有模型／圖片**：紫藍正方形棱柱、琥珀核心、四角鉚釘、肩部狀角柱。
- **現有大小／碰撞**：radius 0.90、height 3.15、scale 1.10；碰撞 rect 1.64×1.64。
- **血量**：108；score 30、XP 12。
- **移動**：速度 0.78（慢）；fixed mode 追擊；scroll mode 直線向下。
- **攻擊**：近戰重擊；windup 0.48s、範圍 1.74（+0.42）、傷害 13、間隔 1.35s；擊退抗性 0.50。

#### 1.3.4 THORNCAST
- **角色定位**：遠程弓箭手。
- **現有模型／圖片**：橄欖綠菱形棱柱、箭頭、弓紋、發光符文。
- **現有大小／碰撞**：radius 0.64、height 2.45、scale 1.16；碰撞 diamond 1.38×1.38。
- **血量**：44；score 22、XP 9。
- **移動**：速度 0.92；fixed mode 與玩家保持距離／後退，攻擊距離 7.4；scroll mode 直線向下，同時攻擊。
- **攻擊**：遠程單發；windup 0.48s，間隔 2.65s；fan 1 發、速度 5.4、半徑 0.22、壽命 6.0s、傷害 6；telegraph 半徑 0.92。

#### 1.3.5 GLOAMJELLY
- **角色定位**：大型分裂怪。
- **現有模型／圖片**：青藍圓形棱柱、頂面發光核、氣泡。
- **現有大小／碰撞**：radius 0.82、height 2.10、scale 1.22；碰撞 circle r 0.82。
- **血量**：88；score 28、XP 14。
- **移動**：速度 0.82；fixed mode 追擊；scroll mode 直線向下。
- **攻擊／技能**：近戰；windup 0.42s、範圍 1.50（+0.42）、傷害 9、間隔 1.40s。
- **死亡分裂**：生成 2 隻 `motejelly`，位置左右偏移 ±0.36、Z +0.18；子體 HP ×0.70、傷害 ×0.65；不會繼承其他 Boss 階段。

#### 1.3.6 MOTEJELLY
- **角色定位**：分裂子體、小型細怪群。
- **現有模型／圖片**：小型青藍圓形棱柱（`_build_gloamjelly(true)`）。
- **現有大小／碰撞**：radius 0.52、height 1.45、scale 1.00；碰撞 circle r 0.52。
- **血量**：34（分裂出場實際再乘 0.70 = 23.8）；score 10、XP 7。
- **移動**：速度 1.38；fixed mode 追擊；scroll mode 直線向下。
- **攻擊**：近戰；windup 0.24s、範圍 1.10（+0.42）、傷害 6（分裂出場再 ×0.65）、間隔 0.95s。

#### 1.3.7 SPOREVENT
- **角色定位**：圖騰堡壘／生成者（spawner）。
- **現有模型／圖片**：紫色直長方棱柱、中央孢子噴口、四角小塔、骨肋。
- **現有大小／碰撞**：radius 0.95、height 2.85、scale 1.25；碰撞 rect 1.46×1.86。
- **血量**：122；score 40、XP 16。
- **移動**：速度 0.42；fixed mode 靠近至 7.6 範圍內停下；scroll mode 直線向下。
- **攻擊／技能**：不直接造成傷害；每 2.9s 生成 1 隻 SPORELING（首次延遲 1.2s、場上同類上限 4、全場最多 10 隻）；生成在自身 ±0.78 偏移；死亡不會再生成。

#### 1.3.8 SPORELING
- **角色定位**：被召喚的細怪群。
- **現有模型／圖片**：橙色小六邊形棱柱、黃色斑點、短鰓。
- **現有大小／碰撞**：radius 0.45、height 1.35、scale 1.05；碰撞 hexagon 0.96×0.96。
- **血量**：18；score 6、XP 3。
- **移動**：速度 1.55；fixed mode 追擊；scroll mode 直線向下。
- **攻擊**：近戰；windup 0.22s、範圍 1.10（+0.42）、傷害 4、間隔 0.95s。

#### 1.3.9 BOG TYRANT（迷你 Boss）
- **角色定位**：Stage 1 迷你 Boss；重裝／範圍射擊型。
- **現有模型／圖片**：重用 `brute` builder，`boss=true` 時加角塔、核心環；綠色身體、黃綠光。
- **現有大小／碰撞**：radius 0.90、height 3.15、scale 1.10；碰撞 rect 1.64×1.64（與 STONEBRUTE 相同）。
- **血量**：440；score 150、XP 24；擊退抗性 0.80。
- **移動／一般攻擊**：速度 0.60；近戰 windup 0.55s、範圍 1.90（+0.42）、傷害 14、間隔 1.30s。
- **Boss 技能**：
  - 第一階段（HP > 50%）：每 4.8s fan 3 發、散角 30°、速度 4.8、半徑 0.23、壽命 6.0s；不召喚。
  - 第二階段（HP ≤ 50%）：速度 ×1.15、攻擊間隔 ×0.85、傷害 ×1.15；每 3.6s fan 5 發、散角 44°、速度 5.0、半徑 0.24、壽命 6.2s；每 8.5s 召喚 2 隻 MIRELING，進階段即召喚一次。
- **生成流程**：段落結束先 `boss_warning`（2.2s，期間場地擴闊到 x1.20），Boss 在已擴闊場地入場；擊敗後掉反應爐並短暫喘息，不鎖捲動。

#### 1.3.10 THORN ORACLE（迷你 Boss）
- **角色定位**：Stage 2 迷你 Boss；法師／遠程型。
- **現有模型／圖片**：重用 `thorncast` builder，`boss=true` 時加方尖碑、核心環；青色身體、粉紅光。
- **現有大小／碰撞**：radius 0.64、height 2.45、scale 1.16；碰撞 diamond 1.38×1.38（與 THORNCAST 相同）。
- **血量**：640；score 200、XP 30；擊退抗性 0.70。
- **移動／一般攻擊**：速度 0.70；近戰 windup 0.50s、範圍 1.55（+0.42）、傷害 16、間隔 1.25s。
- **Boss 技能**：
  - 第一階段（HP > 55%）：每 3.4s fan 5 發、散角 42°、速度 5.1、半徑 0.24、壽命 6.0s；不召喚。
  - 第二階段（HP ≤ 55%）：速度 ×1.15、攻擊間隔 ×0.80、傷害 ×1.15；每 2.6s ring 10 發、速度 4.8、半徑 0.25、壽命 6.0s；每 7.0s 召喚 2 隻 SKITTER，進階段即召喚一次。
- **生成流程**：同 BOG TYRANT；入場前場地擴闊到 x1.40 / zoom 1.30；擊敗後掉反應爐、喘息，進入 Stage 3。

#### 1.3.11 GRAVEMAW（最終 Boss）
- **角色定位**：Stage 3 最終 Boss；多階段彈幕＋召喚＋推進壓力。
- **現有模型／圖片**：獨立 3D 八邊形棱柱——深紫甲胄、骨面具、洋紅燃燒核心、結晶冠、OmniLight；腳下洋紅輪廓。
- **現有大小／碰撞**：radius 1.18、height 4.85、scale 1.05；碰撞 octagon 2.60×2.60。
- **血量**：490 基礎；Stage 3 實際 HP = 490 × 2.4 = 1176；score 250、XP 40；擊退抗性 0.90。
- **移動／一般攻擊**：速度 0.68 × Stage 3 1.16；`push_boss` 模式向玩家推進（Stage 3 `push_speed 0.44`、`push_limit_z 3.4`、追蹤速度 0.32），不是普通近戰巡路；近戰 windup 0.62s、範圍 2.20、傷害 20 × 1.5（Stage 3）、間隔 1.45s。
- **Boss 階段**：
  - 第一階段（HP 100%–66%）：核心洋紅；每 4.2s fan 3 發、散角 28°、速度 5.2、半徑 0.24、壽命 6.5s；不召喚。
  - 第二階段（HP ≤ 66%）：速度 ×1.12、間隔 ×0.88、傷害 ×1.10；核心橙；每 3.3s fan 5 發、散角 44°、速度 5.7、半徑 0.25、壽命 6.5s；每 9.5s 召喚 2 隻 SKITTER，進階段即召喚一次。
  - 第三階段（HP ≤ 33%）：速度 ×1.24、間隔 ×0.78、傷害 ×1.20；核心紅；每 2.6s ring 12 發、速度 5.0、半徑 0.26、壽命 6.0s；每 7.5s 召喚 3 隻 SPORELING，進階段即召喚一次。
- **生成流程**：Stage 3 已是最終闊度，boss_warning 不再擴場；Boss 直接在最闊場地入場；擊敗後勝利。

### 1.4 精英怪（現時是修飾詞，不是新品種）

- 普通怪生成時按 Stage 機率成為精英：Stage 1 / 2 / 3 = **2% / 5% / 8%**。
- 精英共同倍率：HP ×1.75、傷害 ×1.25、速度 ×1.08。
- 兩種 affix：
  - `frenzied`（狂亂）：HP ×1.0、傷害 ×1.0、速度 ×1.18；bar / body color 轉橙黃。
  - `warded`（護佑）：HP ×1.28、傷害 ×1.15、速度 ×0.96；bar / body color 轉青藍。
- **現時外觀**：只改 `body_color` 及血條顏色，沒有金邊底座、王冠或光環；新系統會加入金邊底座＋小型王冠／光環 overlay，不放大普通怪，不另生成新品種。
- 精英生成不套用於 Boss / 迷你 Boss（`stage_boss`、`custom_def` 不走普通生成 pool）。

### 1.5 現有生成隊形／佔位情況

- **固定模式（legacy）**：`FormationSpawner.expand_group` 用 line / v / arc / pincer / columns / scatter / single；X 以 `radius` 及連續座標計，沒有格仔。
- **捲動模式（預設）**：`expand_scroll_group` 用 row / block / wedge / side_columns / big_escort / obstacle_mix；以 `radius` 計距離及 lane 夾邊，Stage 3 先有 `obstacle_mix` 等特殊隊形。
- **重疊現況**：
  - fixed mode 有 `_separate_enemies()` 以圓半徑推開；
  - scroll mode **故意不做怪物兩兩分離**，只保持 X 欄位直線向下，因此不同速度怪有機會前後重疊／穿過。
- **boss 生成**：`StageDirector._spawn_boss()` 經 `combat._spawn_enemy()`，目前只用 `radius` 夾 X，沒有 3×2 / 4×2 / 6×3 格仔預留。
- **Phase F 必須改為**：以 `footprint_tiles` 預留格仔、spawn queue 預留未出場格、scroll 同欄排隊保持深度間距；詳見第 6 節。

### 1.6 現有圖片素材盤點

- `assets/monsters/` 目前不存在，沒有任何怪物 PNG / 圖片可搬。
- 現有怪物外觀全部由 `scripts/combat/enemy.gd` 的 builder 程式生成（棱柱＋程序貼圖）。
- 玩家 VESPER 已有日韓動漫賽璐璐參考素材：
  - `assets/characters/demon_girl/directions/contact_sheet.png`（cutout 方向參考）
  - `assets/characters/demon_girl/parts/`（parts 圖）
  - 本輪只作畫風／粗描邊／硬陰影參考，不改玩家。
- 舊怪物備份安排（Phase F 才執行）：
  - 於 `assets/monsters/legacy/` 建備份，先放 `.gdignore`；
  - 將現時程序 3D 棱柱模型備份為 `legacy/procedural_prism/enemy_models.gd.txt`，並存 4 張現有 QA render；
  - 日後任何被替換的 PNG 先搬入 `legacy/` 再覆蓋，不直接刪除。

---

## 2. 現有怪物分類（Phase A.2）

| 要求分類 | 現有怪物 | 備註 |
|---|---|---|
| 細怪群 | SKITTER、SPORELING、MOTEJELLY | 現時闊度及 HP 最細；SKITTER 快速近戰、SPORELING 被召喚、MOTEJELLY 分裂子體 |
| 普通近戰 | MIRELING | 現時 M 基準（HP 34、最常見） |
| 遠程 | THORNCAST | 單發遠程箭 |
| 衝鋒獸 | **（現時無）** | 不會為此新增物種或改 AI |
| 重裝坦克 | STONEBRUTE | heavy、慢、HP 108、大擊退抗性 |
| 法師 | 普通怪：**（現時無）**；THORN ORACLE 為法師／遠程型迷你 Boss | 不新增普通法師 |
| 分裂怪 | GLOAMJELLY → MOTEJELLY ×2 | 保留死亡分裂行為及子體身份 |
| 飛行怪 | **（現時無）** | 不需要浮空身體，但新底座＋浮空通則會先寫入文件 |
| 圖騰堡壘 | SPOREVENT | 生成者／孢子柱；亦是群體怪 |
| 群體怪 | SPOREVENT | 新造型以「三個頭共用一個底座」表達 |
| 精英 | 任何普通怪 + `frenzied` / `warded` | 修飾詞，非新品種 |
| 迷你 Boss | BOG TYRANT、THORN ORACLE | 各自獨立不再只重用普通怪造型 |
| Boss | GRAVEMAW | 獨立造型，不可由普通怪放大 |
| 堡壘怪（石身／炮塔）／XXL | **（現時無）** | 不會為填滿等級而新增物種 |

> 結論：現有物種不足以填滿所有要求分類；本次只重設計現有 11 個身份，不新增未經確認的怪物物種、名字或技能。

---

## 3. 新尺寸系統校準（Phase B）

### 3.1 一格闊度與三段場地（已確認：固定 tile，欄數隨場地增加）

**一格固定 = `13.20u ÷ 7 = 1.8857u`**（以 Stage 1 通道校準；之後 tile 不變，唔會喺開 Boss 擴場時突然放大怪物）。

| Stage | 通道全闊 | 固定 tile | 可用欄數 = floor(通道 ÷ tile) | 已用格網闊 | 左右餘邊（每邊） | camera zoom |
|---|---|---|---|---|---|---|
| 1 | 13.20u | 1.8857u | **7** | 13.200u | 0.000u | 1.00 |
| 2 | 15.84u | 1.8857u | **8** | 15.086u | 0.377u | 1.22 |
| 3 | 18.48u | 1.8857u | **9** | 16.971u | 0.754u | 1.30 |

- 格網置中對齊通道中線；多出闊度平均分到左右餘邊，不拉闊 tile。
- 怪物、底座、碰撞、sprite 尺寸喺三段場地都使用同一世界尺度。
- 大怪佔多格時以即時欄數判斷能否橫放（例如 Stage 2 8 欄、Stage 3 9 欄；6 格闊 Boss 在 Stage 3 仍有 3 欄剩餘）。
- 原本嘅「tile 跟即時通道 ÷ 7」方案已否決（該方案會令 Stage 2/3 tile 變 2.263 / 2.640u）。

### 3.2 比例衝突與已確認選擇：M 怪高度 vs 1024×1024 畫布

- 一格 = 1.8857u（Stage 1）；玩家高 3.90u。
- M 怪佔 1×1 格、底座闊 = 1 格 = 1.8857u。
- 若 M 怪視覺高度 = 玩家 0.95–1.15 倍 = **3.705–4.485u**，即高／闊 ≈ **1.96–2.38**。
- 但 M 畫布 1024×1024、怪物連底座佔 85% 闊（870px），高度最多 1024px：高／闊最多 ≈ 1.18，實際可視高度只有約 **0.50–0.57 倍玩家高度**。
- 即「M 高度 ≈ 玩家高度」、「1024×1024 方形畫布＋85% 闊」、「1×1 格＋短闊塞滿格仔」三者不能同時成立。

| 方案 | 做法 | 結果 | 影響 |
|---|---|---|---|
| **A（建議）格仔優先** | M 用 1024×1024、85% 闊、矮闊 chibi 方塊身；高度約 0.5–0.6 倍玩家 | 1×1 底座、7 格完整、短闊、方形畫布全部成立；玩家明顯高大過普通怪 | 需要放寬「M 高度 0.95–1.15 玩家」改為約 0.5–0.6 倍 |
| **B 玩家高度優先** | M/S 改用直幅畫布（例如 1024×1536 或 1024×2048），或者把內容縮到 55–65% 闊 | 高度可達玩家 0.95–1.15 倍，但唔再符合 1024² / 85% 闊；1×1 底座上嘅身體會高瘦 | 需改 M/S 畫布規格；格仔視覺會較「站立人仔」 |
| C 重校 tile | 放大 tile 令 1 格接近 0.5×玩家高 | M 可達玩家高度 | 通道只夠約 3–4 隻 M，並違反「約 7 隻 M 填滿通道」 |

> **已確認 Q2 採 A（格仔優先）**：M 用 1024×1024、85% 闊、矮闊 chibi 方塊身；視覺高度約 0.5–0.6 倍玩家；原本「0.95–1.15 倍玩家高度」規則放寬。唔改 M/S 畫布為直幅。

### 3.3 尺寸等級表

| 等級 | footprint | 身體／底座闊 | HP 倍率 | 主要用途 | 生圖畫布（建議） |
|---|---|---|---|---|---|
| S 細怪 | 預留 1×1 格（`Vector2i(1,1)`） | 0.55–0.70 格（`visual_scale` 0.58–0.65） | 0.5 | 成群出現、易碎 | 1024×1024 |
| M 普通怪 | 1×1 | 1.0 格 | 1.0 | 普通近戰／遠程 | 1024×1024 |
| L 大怪 | 2×1 或 1×2 | 2 格長邊 | 3.0 | 重裝／分裂大怪 | 1536×1024 |
| XL 巨怪 | 3×1 或 1×3 | 3 格長邊 | 4.0 | 巨型圖騰／群體怪 | 1536×1024 |
| XXL 堡壘怪 | 2×2 | 2×2 | 6.0 | 石像堡壘／炮塔（現時無） | 2048×1536 |
| MINIBOSS | 3×2 或 4×2 | 3–4 格 × 2 格 | 約 20 | 段落 Boss | 2048×1536（建議，你原文未指定，見 Q6） |
| BOSS | 4–6 格闊 | 自訂格數 | 獨立（無固定倍率） | 最終 Boss | 2048×1536 |

**`visual_scale` 定義**
- 用於把圖片底座自動 fit 落 footprint；不需逐隻手調。
- 世界底座闊 = `footprint_tiles.x × visual_scale × tile`；深 = `footprint_tiles.y × visual_scale × tile`。
- 非 S 級一律 1.0；S 級因為只預留 1×1 格但底座較細，`visual_scale` = 0.58–0.65。
- 碰撞矩形 = 上述實際底座大小；格仔預留 = `footprint_tiles`。S 級「佔 1×1 格，但底座／碰撞只有 0.58–0.65 格」（已確認 Q5）。

### 3.4 每隻怪物新資料欄位（已確認）

`base_color` 定義為**底座發光邊顏色**（配合生圖模板 `glowing {base_color} rim`）；身體配色沿用現有 `color` / `bar_color` / `accent_color`。

| ID | size_class | footprint_tiles | visual_scale | 底座／碰撞 闊×深（Stage 1, u） | hp_multiplier | base_hp | 新實戰 HP（按 class 重算） | base_color（底座邊） | spawn_weight | 畫布 |
|---|---|---|---|---|---|---|---|---|---|---|
| `mireling` | M | (1,1) | 1.0 | 1.886 × 1.886 | 1.0 | 34.0 | **34** | 紫 `#9B6CFF` | 62 | 1024×1024 |
| `skitter` | S | (1,1) | 0.62 | 1.169 × 1.169 | 0.5 | 34.0 | **17** | 紫 `#9B6CFF` | 20 | 1024×1024 |
| `sporeling` | S | (1,1) | 0.65 | 1.226 × 1.226 | 0.5 | 34.0 | **17** | 紫 `#9B6CFF` | 22 | 1024×1024 |
| `motejelly` | S | (1,1) | 0.58 | 1.094 × 1.094 | 0.5 | 34.0 | **17** | 紫 `#9B6CFF` | 0 | 1024×1024 |
| `thorncast` | M | (1,1) | 1.0 | 1.886 × 1.886 | 1.0 | 34.0 | **34** | 青 `#5BE7FF` | 16 | 1024×1024 |
| `brute` | L | (2,1) | 1.0 | 3.771 × 1.886 | 3.0 | 34.0 | **102** | 橙 `#FF9A3D` | 7 | 1536×1024 |
| `gloamjelly` | L | (2,1) | 1.0 | 3.771 × 1.886 | 3.0 | 34.0 | **102** | 紫 `#9B6CFF` | 14 | 1536×1024 |
| `sporevent` | XL | (3,1) | 1.0 | 5.657 × 1.886 | 4.0 | 34.0 | **136** | 紫 `#9B6CFF` | 5 | 1536×1024 |
| `bog_tyrant` | MINIBOSS | (3,2) | 1.0 | 5.657 × 3.771 | 20.0 | 34.0 | **680** | 紅 `#FF4F6A` | 0 | 2048×1536 |
| `thorn_oracle` | MINIBOSS | (4,2) | 1.0 | 7.543 × 3.771 | 20.0 | 34.0 | **680** | 紅 `#FF4F6A` | 0 | 2048×1536 |
| `gravemaw` | BOSS | (6,3) | 1.0 | 11.314 × 5.657 | 1.0（Boss 獨立） | 490.0 | **490**（Stage 3 ×2.4 = 1176） | 紅 `#FF4F6A` | 0 | 2048×1536 |

**HP 重算（已確認 Q3：按 class 重算）**
- 常規 class 共用 `base_hp = 34.0`：S ×0.5 = 17、M ×1 = 34、L ×3 = 102、XL ×4 = 136、XXL ×6 = 204、MINIBOSS ×20 = 680；BOSS 獨立，`base_hp = 490.0`、`hp_multiplier = 1.0`。
- 對比現時：MIRELING 34→34；SKITTER 22→17；SPORELING 18→17；MOTEJELLY 34→17（分裂出場再 ×0.7 = 11.9）；THORNCAST 44→34；STONEBRUTE 108→102；GLOAMJELLY 88→102；SPOREVENT 122→136；BOG TYRANT 440→680；THORN ORACLE 640→680；GRAVEMAW 490 不變。
- Stage 2/3 的 HP 倍率（×1.6 / ×2.4）與精英倍率維持照乘；BOG TYRANT / THORN ORACLE 係自訂 mini-boss，仍不乘 Stage HP。
- 分數、XP、掉落、傷害、速度、攻擊間隔不變。

**`spawn_weight` 說明**
- 新增 `spawn_weight` 作為每隻怪的基礎權重；`motejelly`、Boss 為 0。
- 現有 Stage `enemy_pool` 的逐 Stage 權重繼續作 override，避免即時改動 Stage 1/2/3 分佈：
  - MIRELING 62 / 26 / 16；SPORELING 22 / 12 / 10；THORNCAST 16 / 16 / 14；SKITTER — / 20 / 16；GLOAMJELLY — / 14 / 12；SPOREVENT — / 5 / 6；BRUTE — / 7 / 8；MOTEJELLY 只經分裂；Boss 只經流程召喚。
- 已確認：`spawn_weight` 作基礎權重，但保留 Stage `enemy_pool` 逐 Stage override；不直接取代，避免改動現時分佈。

**底座顏色（`base_color`）**
- 普通／細怪／分裂／圖騰：紫 `#9B6CFF`
- 遠程：青 `#5BE7FF`
- 重裝：橙 `#FF9A3D`
- 精英：金 `#FFD166`（runtime overlay，覆蓋原本底座邊色）
- 迷你 Boss／Boss：紅 `#FF4F6A`

---

## 4. 每隻怪物新形狀方向（Phase C）

### 4.1 共通形狀語言

- **頭／面占全身 35–40%**，放大眼、眉、口、角／帽，細畫面都認到表情。
- **身體短而闊**，方形／梯形／水滴／圓球，填滿底座；不寫實、不拉長。
- **手腳短粗**；武器、角、翼、尾、帽伸到接近格仔邊緣。
- **正面偏向俯視**：面向畫面下方，見到整個臉同少量頭頂。
- **底座**：深色石板、圓角、粗暗描邊、發光色邊；大小 = 實際底座／碰撞 footprint（S 見 Q5），底部對齊同一條基線。
- **賽璐璐**：平塗色塊、每種物料最多三層（底色／硬邊影／少量高光）、冷色 rim light 同一邊、眼睛／核心最亮。
- 全部用同一套粗描邊、同一光源（左上主光、右後冷 rim light）。不抄 BALL x PIT 任何造型。

### 4.2 逐隻新造型方向

#### 4.2.1 MIRELING → M（1×1，普通近戰）
- **方向**：chibi 沼澤小鬼／蛙面哥布林；保留綠色皮膚、琥珀眼、沼澤耳角、肉瘤。
- **頭／臉**：大圓蛙頭，佔身高約 38%；半垂大琥珀眼、闊嘴、兩隻象牙小牙；頭頂有幾粒苔蘚肉瘤。
- **身體／手腳**：短闊方形肩、深青苔綠短蓑衣／兜帽；短粗手臂，一隻手持**粗短沼澤木棒**斜舉；短腿分開站穩。
- **底座**：1×1 格圓角深石板，紫色發光邊；木棒同耳角貼近格邊但不穿格。
- **Prompt 變數**：species=`chibi swamp bog imp with oversized frog-like head and moss warts`；role=`basic melee bruiser`；weapon=`chunky bog-wood club held diagonally`；base_color=`violet`。
- **畫布**：1024×1024；4 張候選。

#### 4.2.2 SKITTER → S（預留 1×1，底座約 0.62 格，細怪群）
- **方向**：簡化版小惡魔跑手（同一 SKITTER 物種，不是另一種 imp）；洋紅皮膚、桃紅高光、深紫角。
- **頭／臉**：頭占全身近 45%；兩隻斜吊大黃眼、裂嘴尖牙、一對短粗彎角。
- **身體／手腳**：水滴／圓球身，前傾衝刺；兩隻誇張大爪套（代替武器）；背後兩片小蝠翼貼近格邊；短腿。
- **底座**：0.62 格方形石板（置中於 1×1 預留格），紫色發光邊。
- **Prompt 變數**：species=`tiny chibi magenta imp runner with oversized grinning head and stubby horns`；role=`fast swarm skirmisher`；weapon=`no weapon, oversized sharp claws`；base_color=`violet`。
- **畫布**：1024×1024；4 張候選。

#### 4.2.3 SPORELING → S（預留 1×1，底座約 0.65 格，細怪群）
- **方向**：圓滾菇菇孢子小怪；保留橙桃色菇帽、黃色發光斑點，與 SPOREVENT 同一孢子植物家族。
- **頭／臉**：巨大菇帽就是頭，佔全身約 40%；帽下有一隻超大橙黃圓眼＋小闊嘴，表情呆萌。
- **身體／手腳**：水滴短身、兩隻粗短根足；帽邊有 3–4 粒發光孢子包；無武器；帽緣貼近格邊。
- **底座**：0.65 格石板，紫色發光邊。
- **Prompt 變數**：species=`tiny chibi mushroom spore sprite with oversized spotted cap head and one huge glowing eye`；role=`spawned swarm minion`；weapon=`no weapon, glowing spore caps`；base_color=`violet`。
- **畫布**：1024×1024；4 張候選。

#### 4.2.4 STONEBRUTE → L（2×1，重裝坦克）
- **方向**：重裝石甲 chibi 鬼／小鬼巨漢；保留紫藍石甲、琥珀核心、方形肩線，但放大成橫向填滿 2 格的堡壘感坦克。
- **頭／臉**：頭相對細（重裝例外），藏在盔甲高領中；只露大塊下顎、兩粒發光琥珀眼、粗短獠牙，保留辨識。
- **身體／手腳**：梯形上身、左右兩塊**方形巨石肩甲**；兩條誇張粗大前臂；一隻手抱**巨型石板盾**（佔大半身），另一隻手拖**缺口石槌**；雙腳短粗分開。
- **底座**：2×1 格圓角石板（橫向），橙色發光邊；盾、槌、肩甲貼近左右格邊。
- **Prompt 變數**：species=`chibi stone-armored ogre brute with massive square pauldrons and tiny helmeted face`；role=`heavy tank`；weapon=`giant chipped stone slab shield and stone mallet`；base_color=`orange`。
- **畫布**：1536×1024；4 張候選。

#### 4.2.5 THORNCAST → M（1×1，遠程）
- **方向**：蘆葦兜帽 chibi 弓弩手；保留橄欖綠、蘆葦／荊棘、琥珀發光箭。
- **頭／臉**：頭占 35–38%；巨大尖頂兜帽／蘆葦花苞帽，帽簷下露兩隻琥珀色大眼；帽尖、荊棘角令剪影拉高。
- **身體／手腳**：較窄身的短披風、短粗手臂；身側橫抱一把** oversized 活木荊棘弩／大弓**（弩臂貼近格邊）；背後箭筒插 2–3 支發光箭，短靴。
- **底座**：1×1 格石板，青色發光邊。
- **Prompt 變數**：species=`chibi reed-hooded bog archer with oversized pointed hood and glowing amber eyes`；role=`ranged thorn archer`；weapon=`oversized living-wood thorn crossbow at his side`；base_color=`cyan`。
- **畫布**：1024×1024；4 張候選。

#### 4.2.6 GLOAMJELLY → L（2×1，分裂怪）
- **方向**：特闊深海發光果凍怪；保留青藍半透明感、青檸發光核；強調「就嚟裂開」。
- **頭／臉**：果凍身體本身係頭；兩隻半垂大黃綠眼、細小圓嘴，佔身體上半；表情呆滯。
- **身體／手腳**：扁闊水滴／布丁形狀，橫向填滿 2 格；短粗觸手狀小手；體內有**明顯鋸齒裂紋**由頂部延伸至核心，裂縫透出青檸光；3–4 粒氣泡。
- **底座**：2×1 格石板，紫色發光邊；黏液邊緣貼近格邊。
- **Prompt 變數**：species=`wide chibi abyssal slime blob with sleepy glowing eyes and a bright jagged split crack around its glowing lime core`；role=`large splitter`；weapon=`no weapon, exposed glowing core`；base_color=`violet`。
- **畫布**：1536×1024；4 張候選。

#### 4.2.7 MOTEJELLY → S（預留 1×1，底座約 0.58 格，分裂子體）
- **方向**：GLOAMJELLY 的迷你同種幼體，不是另一款史萊姆；同一青藍色、同一青檸核、同一裂紋語言。
- **頭／臉**：圓水滴身，占滿小型底座；一隻超大青檸圓眼＋細小裂嘴（比 GLOAMJELLY 更簡化）；頭頂一道小裂紋。
- **身體／手腳**：小水滴身、兩粒短圓觸手；核心燈泡般發光；無武器。
- **底座**：0.58 格石板，紫色發光邊。
- **Prompt 變數**：species=`mini chibi cyan slime droplet with one huge glowing lime eye and a small crack on top, child form of the larger slime`；role=`swarm split child`；weapon=`no weapon, tiny glowing nucleus`；base_color=`violet`。
- **畫布**：1024×1024；4 張候選。

#### 4.2.8 SPOREVENT → XL（3×1，圖騰堡壘／群體怪）
- **方向**：三頭孢子圖騰柱群落，共用一個 3×1 底座；保留深紫、桃紅、橙色噴口、孢子；由「生成者」身份變成明顯嘅群體守門圖騰。
- **頭／臉**：中央最高主頭：大兜帽菇帽、一隻橙黃大獨眼、半開噴口嘴；左右兩個較矮側頭：一粒苦惱眼、一個咧嘴笑，三個表情各不同。
- **身體／手腳**：三條粗短菌柄由同一石質根座長出；底部有紫黑甲殼／根鬚抓地；兩側有粗短根臂抱孢子囊；帽緣／角刺貼近左右格邊；噴口透光呼應生成技能。
- **底座**：3×1 格石板，紫色發光邊；整個底座被菌柄、根甲、孢子囊塞滿。
- **Prompt 變數**：species=`three-headed chibi fungal totem colony sharing one wide base, one tall central mushroom priest head with one huge eye and two smaller heads with different funny expressions, purple shell and glowing orange spore vents`；role=`spawner totem fortress`；weapon=`no weapon, glowing spore vents and root scepter arms`；base_color=`violet`。
- **畫布**：1536×1024；4 張候選。

#### 4.2.9 BOG TYRANT → MINIBOSS（3×2，重裝型迷你 Boss）
- **方向**：沼澤蟾蜍鬼王／泥沼暴君，與 STONEBRUTE 同世界觀但**獨立輪廓**，不是把 BRUTE 放大。
- **頭／臉**：巨大蟾蜍鬼王頭占全身約 38%；兩粒燈籠大黃綠眼、超闊裂嘴、金牙、苔蘚長鬚；頭頂蘆葦／石筍王冠。
- **身體／手腳**：矮闊梯形身、三層荷葉／石甲披肩、方形巨石肩；粗短雙臂一手舉**巨型沼澤石槌**、一手持裂紋木盾；腰間有斷裂鎖鏈；粗腿踩實 3×2 底座。
- **底座**：3×2 格圓角深石板，紅色發光邊；四角有苔石小柱；整個王座式底座被身體、武器、披風塞滿。
- **Prompt 變數**：species=`chibi toad-ogre swamp tyrant king with huge wide grinning toad head, moss beard and reed-stone crown`；role=`heavy mini-boss`；weapon=`giant waterlogged bog-stone warhammer and cracked wooden shield`；base_color=`crimson red`。
- **畫布**：2048×1536；4 張候選。

#### 4.2.10 THORN ORACLE → MINIBOSS（4×2，法師／遠程型迷你 Boss）
- **方向**：蘆葦神諭大祭司／荊棘巫祝；由 THORNCAST 的蘆葦射手世界觀升級，但係**獨立法師／神諭者輪廓**，不是放大 THORNCAST。
- **頭／臉**：巨大高聳鹿角荊棘冠＋深兜帽；帽下三隻發光青眼（或一對大眼＋額頭第三眼）；表情神秘。
- **身體／手腳**：三角形長袍由肩部展開，佔滿 4 格闊底座；短粗手臂從袍袖伸出；一手持**大型新月荊棘弓**，另一手托**懸浮青色神諭魔球**；背後有數條粗短蘆葦辮／符文帶；帽角、弓臂、袍擺貼近格邊。
- **底座**：4×2 格圓角石板，紅色發光邊；四角有蘆葦／方尖小碑；袍擺在底座上鋪開。
- **Prompt 變數**：species=`chibi antlered reed oracle high priest with oversized thorn-antler crown, deep hood and glowing cyan eyes`；role=`mage ranged mini-boss`；weapon=`large crescent thorn bow in one hand and a floating cyan oracle orb in the other`；base_color=`crimson red`。
- **畫布**：2048×1536；4 張候選。

#### 4.2.11 GRAVEMAW → BOSS（6×3，最終 Boss）
- **方向**：深淵巨門祭司／骨面魔王；保留深紫、骨面具、洋紅燃燒核心、水晶冠；**獨立 Boss 造型**，不能由任何普通怪放大。
- **頭／臉**：巨大骨面具頭占全身約 35%；面具下多對發光洋紅眼；兩側超巨型新月角貼近 6 格底座左右邊；頭頂水晶冠。
- **身體／手腳**：背後係由裂開深淵石門／法輪構成嘅巨大肩背（佔大半月牙形剪影）；胸前**燃燒深淵核心**（隨階段洋紅→橙→紅）；粗大骨甲前臂／六隻短粗骨爪由披風伸出；破爛祭祀長袍由腰部向兩側鋪開；符文鎖鏈。
- **底座**：6×3 格大型裂紋封印石板，紅色發光邊，四角／邊緣有深淵眼紋；底座與巨門肩背融合，但保留清楚 6×3 底板範圍。
- **Prompt 變數**：species=`colossal chibi abyssal horned priest-king with huge bone mask, multiple glowing magenta eyes, giant crescent horns and a burning dark core in a cracked abyss gate frame`；role=`final boss`；weapon=`six chunky skeletal clawed hands and a blazing abyssal core`；base_color=`crimson red`。
- **畫布**：2048×1536；4 張候選；三個階段用同一基礎 sprite，不同核心／眼睛色由 runtime tint 或第二層發光 overlay 表達（Phase F 再定）。

### 4.3 位置語言對照（唔改技能）

| 定位 | 怪物 | 形狀語言 |
|---|---|---|
| 近戰 | MIRELING | 方肩、大頭、短粗手、木棒斜舉 |
| 細怪群 | SKITTER、SPORELING、MOTEJELLY | 水滴／圓形、單一大眼／大嘴、細節少 |
| 遠程 | THORNCAST | 蘆葦兜帽、身側大弩／弓、箭筒 |
| 重裝坦克 | STONEBRUTE | 梯形身、頭藏肩甲、巨盾／石槌 |
| 分裂怪 | GLOAMJELLY → MOTEJELLY | 裂紋＋核心；子體是同種縮小版 |
| 圖騰堡壘／群體怪 | SPOREVENT | 三個不同表情的頭共用一個 3×1 底座、根／孢子囊 |
| 法師型迷你 Boss | THORN ORACLE | 三角長袍、高聳鹿角帽、浮空魔球、大弓 |
| 重裝型迷你 Boss | BOG TYRANT | 蟾蜍鬼王、蘆葦王冠、巨槌巨盾、低重心王座 |
| 最終 Boss | GRAVEMAW | 骨面巨角、深淵門肩背、燃燒核心、裂紋 6×3 封印底座 |

---

## 5. 賽璐璐風格規格（Phase D）與生圖計劃（Phase E）

### 5.1 統一畫風鎖

- **風格**：日韓動漫賽璐璐（Japanese/Korean anime cel shading）；chibi／SD 比例；不是像素風、不是 3D 膠感、不是寫實油畫。
- **描邊**：深紫 `#1B1230`（有機綠色怪物可用深啡紫 `#24162B`），粗而乾淨；1024 圖上約 **4–7px**；1536 闊圖按比例約 6–10px；2048 闊圖約 8–13px。
- **色塊**：每種物料最多三層：底色、硬邊陰影、少量高光；**硬邊、無柔和漸變**。
- **光源**：左上主光；右後方冷色 rim light（青藍 `#7FE7FF` 或淡紫 `#B8A6FF`）；全部怪物一致。
- **色彩**：飽和但非螢光；主色深淵紫、青、暗紅，金色只作點綴；暗影用同色相偏紫／偏藍，不用灰黑死黑。
- **眼睛／核心**：最亮、最高對比，少量 emissive halo；其餘地方不用大範圍 glow。
- **底座**：深色石質、圓角、粗描邊、邊緣發光（紫／青／橙／金／紅）；底部在同一基線；石面可有一兩道裂紋但不可搶主體。
- **禁止**：pixel art、voxel、photorealistic、painterly、soft gradient、thin limbs、side/back view、multiple monsters、cropped body、background scenery、watermark、text、copied character。

### 5.2 生圖模板（每個身份 4 張候選）

```
single original abyss monster game sprite,
{species}, {role},
front view facing the viewer,
slightly high-angle top-down game view,
chunky square footprint,
oversized head, short thick limbs,
body filling the frame,
standing on a dark square stone slab
with glowing {base_color} rim,
holding {weapon},
Japanese Korean anime cel shading,
flat color blocks, two-tone hard-edged shadows,
clean thick dark outline, cool rim light,
glowing eyes, centered, full body visible,
readable silhouette at small size,
transparent background, no text
```

**Negative prompt**

```
pixel art, voxel, realistic, photorealistic,
painterly, soft gradient shading, thin limbs,
realistic proportions, side view, back view,
multiple monsters, cropped body, background scenery,
copied character, watermark, text
```

**統一附加條件（建議加在每次生成，唔改主模板意思）**
- 所有候選同一角色、同一底座、同一光源方向；唔要換武器角度或服裝。
- 唔可以出現 BALL x PIT 角色、其他遊戲角色、既有 IP、logo、文字。
- 底座闊 = 規格所列 footprint；`S` 級底座較細但仍在 1×1 格中心。
- 模板保留 `chunky square footprint` 原句；L 2×1、XL 3×1、迷你 Boss、Boss 在該次生成另加 `wide rectangular stone slab matching the wide footprint`，避免生成器把底座畫成 1×1 正方。

### 5.3 畫布、命名與輸出流程

| 等級 | 畫布 | 內容要求 |
|---|---|---|
| S / M | 1024×1024 | 怪物＋底座佔畫布闊約 85%；底座底邊對齊基線（可留少量安全邊） |
| L / XL | 1536×1024 | 同上；橫向底座完整可見 |
| XXL / MINIBOSS / BOSS | 2048×1536 | 同上；Boss 不可裁切角／武器 |

- 每隻怪物先出 **4 張候選**，唔覆蓋任何現有素材。
- 候選位置（Phase E 才建立）：
  - `assets/monsters/candidates/{id}/monster_{id}_{size_class}_cand1..4.png`
  - `docs/renders/monster_redesign/contact_{id}.png`（4 張一排／2×2，同一尺寸 normalize）
- 最終命名：`assets/monsters/monster_{id}_{size_class}.png`
- 舊素材備份：`assets/monsters/legacy/`（放 `.gdignore`；先備份現有程序 3D 模型碼及 showcases，再備份任何被替換 PNG）。
- 4 張候選經你逐隻確認後，才做去背／normalize（底座闊≈85%、基線對齊）→ 覆蓋 final PNG → 寫入 Godot。
- 本地已有 ComfyUI API 及 Qwen Image Edit / BiRefNet 流程可作 Phase E 執行（見 `docs/reference/comfyui_preflight_report.md`）；**本 Phase A 未呼叫任何生成 API**。

### 5.4 Prompt 變數總表

| ID | size_class | species | role | weapon | base_color |
|---|---|---|---|---|---|
| mireling | M | chibi swamp bog imp, oversized frog-like head, moss warts | basic melee bruiser | chunky bog-wood club held diagonally | violet |
| skitter | S | tiny chibi magenta imp runner, oversized grinning head, stubby horns | fast swarm skirmisher | no weapon, oversized sharp claws | violet |
| sporeling | S | tiny chibi mushroom spore sprite, oversized spotted cap head, one huge glowing eye | spawned swarm minion | no weapon, glowing spore caps | violet |
| brute | L | chibi stone-armored ogre brute, massive square pauldrons, small helmeted face | heavy tank | giant chipped stone slab shield and stone mallet | orange |
| thorncast | M | chibi reed-hooded bog archer, oversized pointed hood, glowing amber eyes | ranged thorn archer | oversized living-wood thorn crossbow | cyan |
| gloamjelly | L | wide chibi abyssal slime blob, sleepy glowing eyes, jagged split crack, lime core | large splitter | no weapon, exposed glowing core | violet |
| motejelly | S | mini chibi cyan slime droplet, one huge glowing lime eye, small top crack | swarm split child | no weapon, tiny glowing nucleus | violet |
| sporevent | XL | three-headed chibi fungal totem colony sharing one wide base, purple shell, orange spore vents | spawner totem fortress | no weapon, glowing spore vents and root scepter arms | violet |
| bog_tyrant | MINIBOSS | chibi toad-ogre swamp tyrant king, huge grinning toad head, moss beard, reed-stone crown | heavy mini-boss | giant waterlogged bog-stone warhammer and cracked wooden shield | crimson red |
| thorn_oracle | MINIBOSS | chibi antlered reed oracle high priest, oversized thorn-antler crown, deep hood, cyan eyes | mage ranged mini-boss | large crescent thorn bow and floating cyan oracle orb | crimson red |
| gravemaw | BOSS | colossal chibi abyssal horned priest-king, huge bone mask, multiple glowing magenta eyes, giant crescent horns, burning dark core, cracked abyss gate frame | final boss | six chunky skeletal clawed hands and blazing abyssal core | crimson red |

---

## 6. Phase F Godot 整合（方案／已全部實作）

> 以下為 Phase F 方案；**已全部實作並驗收**，實際結果、偏差與 QA 證據見第 8 節。早期第 1–5 節保留為 Phase A／E 當時的檢查紀錄。

### 6.1 Sprite 呈現、pivot、自動縮放

- 新增 2D 面向鏡頭的怪物 sprite rig（沿用 VESPER cutout 的「世界內直立 sprite」概念，不改 VESPER 本身）；每隻怪物用 `monster_{id}_{size_class}.png`。
- Pivot 統一在**底座中心**（XZ 中心、Y 貼地；底座底邊對齊基線）；建立時對齊基線。
- 自動 fit：`world_base_width = footprint_tiles.x × visual_scale × tile`；`world_base_depth = footprint_tiles.y × visual_scale × tile`；由圖片底座像素範圍換算 scale，唔逐隻手調。
- S 級：預留 1×1 格；實際底座／碰撞 = `visual_scale × 1.8857u`（0.58–0.65 格）；生成時佔 1×1 格，與其他怪保持 1 格預留距離。
- `tile` 固定 = `1.8857u`；Stage 1 / 2 / 3 可用欄數 = 7 / 8 / 9，格網置中，左右餘邊 0 / 0.377u / 0.754u。pre-boss 擴場時只增加可用欄位，唔改 tile、唔改怪物世界尺寸；camera zoom 保持現有 [1.00, 1.22, 1.30]。

### 6.2 碰撞：底座 footprint 矩形

- 所有怪物改為**軸對齊底座矩形碰撞**（`footprint_tiles × visual_scale × tile`）；唔再用圓形或上一輪的多邊形 hit shape。
- 波撞四條邊：按該邊法線反彈；角位按最近邊界法線；位置校正至底座外 + 小 skin。
- 保留 sub-step 防穿透、命中冷卻、穿透、消耗、暴擊、擊退。
- 移除／停用 `Enemy.hit_polygon_local` 對怪物碰撞的依賴；`HitShape` 幾何可保留作其他用途或清理。
- 生成、夾邊、分離、技能都以 footprint 計，不再用 legacy `radius`。

### 6.3 格仔佔位與隊形

- 以固定 `tile = 1.8857u` 計格網；Stage 1 / 2 / 3 = 7 / 8 / 9 欄（置中）。每個生成 entry 先計 `footprint_tiles`，預留所有重疊格；已被大怪佔用的格不可再生成任何怪。
- Spawn queue 入隊時已預留格；未出場的預留格同樣計入，避免同一格重複生成。
- 固定模式分離改用 footprint 矩形 overlap；捲動模式保留「不橫向偏離欄位」，但新加**前後排隊**：同一欄／重疊欄的怪以 footprint 深度保持最小距離，快怪追到慢怪只能跟在後面，不可穿過；保持現有捲動、生成節奏與速度設定。
- 大怪（L 2×1、XL 3×1、迷你 Boss 3×2/4×2、Boss 6×3）以格仔為單位預留；Boss 入場前清空／預留所需格；分裂子體（2 隻 MOTEJELLY）生成時搵相鄰空位（左右優先），找不到才排後。
- 特殊隊形（row / block / wedge / side_columns / big_escort / obstacle_mix）保留名字與用途，但內部改用格仔位置；Stage 3 `special_formation_count = 5` 以「單位格」重新計預算。
- 目標：維持 7 隻 M 可橫排填滿 Stage 1 嘅 7 欄；Stage 2/3 因通道擴闊變 8/9 欄，可橫排企多 1–2 隻 M；所有欄位對齊通道中線。

### 6.4 動畫、精英、血條、死亡

- **待機／行進**：上下浮動＋squash，總縮放幅度 ≤ ±5%；底座位置不變。
- **攻擊前搖**：身體向後縮、眼睛／武器／底座邊發光；保留現有 windup 時間及紅圈預示。
- **受擊**：0.06s 白閃（shader／modulate）＋短暫壓扁；不改格仔位置；保留現有 hit flash 的冷卻與命中邏輯。
- **死亡**：爆開粒子（沿用 `Fx.death_burst`，加賽璐璐粒子）＋靈魂球（新 small FX）＋底座裂開淡出；Boss 用更大版本。
- **精英**：金色底座發光邊 overlay + 小皇冠／光環 overlay；保留 `frenzied` / `warded` 配色提示；不放大，不覆蓋原本底座形狀。
- **血條（已確認 Q4）**：普通怪／精英**不顯示血條**；沿用現有攻擊 `!` 提示及迷你 Boss／Boss 右側欄血條；不改 HUD UI 位置，不新增頭頂血條。
- **Boss 階段**：GRAVEMAW 三階段核心／眼睛色沿用現有 phase color；可在 sprite 上加發光 overlay，不需重畫三套全身圖。

### 6.5 實際改動檔案（Phase F）

- 資料：`scripts/combat/enemy_definition.gd`、`scripts/combat/combat_data.gd`（新欄位、`hp = base_hp * hp_multiplier`、`footprint_world()`、`sprite_path()`、`TILE_WIDTH`、class HP 基底／倍率、class 顏色、`spawn_weight`）
- 新格仔 helper：`scripts/combat/grid_layout.gd`（7/8/9 欄、`try_reserve`、`expand_scroll_grid_group`、`find_free_spot`、`overlaps_active`、`find_free_spots_near`）
- 怪物：`scripts/combat/enemy.gd`（billboard `Sprite3D` rig、pivot 在底座中心、footprint 自動 fit、浮動／squash ≤ ±5%、前搖後縮＋發光、0.06s 受擊白閃＋壓扁、死亡縮扁淡出、Boss `PhaseGlow`／`_core_mat` 階段色保留）
- 碰撞：`scripts/combat/ball.gd`、`scripts/combat/hit_shape.gd`（`circle_vs_rect`；sub-step、命中冷卻、穿透、消耗、暴擊、擊退不變）
- 生成／隊形：`scripts/combat/stage_director.gd`、`scripts/combat/combat_scene.gd`、`scripts/combat/scroll_manager.gd`（格仔普通生成、格仔 scroll formation queue 連預留格、Boss 入場對齊＋上游閃避、分裂／召喚／生成者搵空位、scroll 同欄前後排隊；`formation_spawner.gd` 舊 continuous helper 保留比 legacy fixed mode／舊測試）
- HUD：`scripts/combat/hud.gd`（只加 `_draw_elite_overlays()`：金邊底座框＋小王冠；`_draw_enemy_bars()` 只畫 `!` 提示；UI panel rect 全部不變）
- 死亡 FX：`scripts/combat/fx.gd`、`scripts/combat/pixel_art.gd`（`soul_orb()`、`base_crack()`、`crack` 程序貼圖）
- 新素材／QA／測試：`assets/monsters/monster_{id}_{size_class}.png`、`tools/qa_phasef_showcase.gd`、`tools/qa_phasef_grid_overlay.gd`、`tools/qa_phasef_bounce.gd`、`tools/test_scroll_mode.gd`（Phase F 測試）、`tools/test_phase3.gd`、`tools/test_phase5.gd`、`tools/test_arena_bounds.gd`、`tools/test_stage_director.gd`（更新被新 HP／footprint／格仔生成影響的舊 expectation）
- **不改**：`scripts/combat/player.gd`、玩家角色模型／素材、`ui_layout_baseline.json`、現有 UI 面板位置尺寸、Stage 技能數值、Boss 攻擊參數、掉落表、關卡時長與寬度倍率。`scripts/combat/arena_builder.gd` 的未提交修改屬本輪之前既有工作，本輪沒有改。

### 6.6 驗收計劃（全部完成，證據見第 8 節）

1. 全怪物 contact sheet：11 個身份同一 tile 比例並排＋ VESPER cutout 對照（`final/final_monster_lineup.png`）。
2. 戰鬥場景混合隊形：S＋M＋遠程＋L＋XL 各一（另加精英列），7 欄 grid、佔位、無重疊；迷你 Boss 3×2/4×2（8 欄）與 Boss 6×3（9 欄）入場測試。
3. 正常遊戲鏡頭距離截圖（`final/qa/showcase/`）。
4. 波撞 MIRELING 與 BRUTE 四邊反彈方向、角位、高速不穿透（`bounce_four_sides.log`＋tests）。
5. 畫風一致性：Phase E final 11 張已按同一賽璐璐規格產出，並在 Godot 遊戲鏡頭確認。
6. UI layout regression：`test_combat_hud_layout.gd` 通過、普通怪／精英無血條、玩家相關 suites 通過。
7. 全套 tests、`--headless --import`、正常啟動 smoke、rendered QA、perf smoke：全部 0 error。

---

## 7. 已確認決策（2026-12-25）

| # | 項目 | 最終決定 |
|---|---|---|
| Q1 | tile 與欄數 | 固定 tile = **1.8857u**；Stage 1 / 2 / 3 欄數 = **7 / 8 / 9**，格網置中，左右餘邊 0 / 0.377u / 0.754u；怪物世界尺寸不變 |
| Q2 | M 高度 vs 畫布 | **格仔優先**：M 用 1024×1024、85% 闊、矮闊 chibi，視覺高度約玩家 0.5–0.6 倍；放寬 0.95–1.15 倍高度規則 |
| Q3 | HP | **按 class 重算**：S 17、M 34、L 102、XL 136、XXL 204、MINIBOSS 680；BOSS GRAVEMAW 保持 490 基礎；詳見 3.4 |
| Q4 | 血條 | **普通怪／精英不顯示血條**；只保留攻擊 `!` 提示與迷你 Boss／Boss 右側欄血條 |
| Q5 | S 細怪底座 | 預留 1×1 格；實際底座／碰撞 0.58–0.65 格（`visual_scale`） |
| Q6 | 迷你 Boss | BOG TYRANT 3×2、THORN ORACLE 4×2；用 2048×1536 畫布；GRAVEMAW 6×3 |
| Q7 | SPOREVENT | 3×1 三頭孢子圖騰（群體怪＋圖騰堡壘），保留生成 SPORELING 行為 |
| Q8 | `spawn_weight` | 新欄位作基礎權重；保留 Stage `enemy_pool` override |
| Q9 | 捲動防重疊 | 保持 X 欄位，加前後排隊／Z 深度間距；快怪不可穿過慢怪 |

### 已完成：Phase E 候選圖（2026-12-25）

- 11 隻怪物 × 4 張 = **44 張**透明背景 PNG，全部 RGBA、尺寸正確（S/M 1024×1024；L/XL 1536×1024；MINIBOSS/BOSS 2048×1536）。
- 生成：本機 ComfyUI Qwen Image Edit 2511 FP8 + Multiple-Angles LoRA、12 steps；wide 用 RealESRGAN_x4plus_anime_6B 放大；白底 flood-fill + guide mask 去背、底座對齊基線。
- 候選：`assets/monsters/candidates/{id}/monster_{id}_{class}_cand{1..4}.png`
- Contact sheets：`docs/renders/monster_redesign/candidates/contact_{id}.png`
- 管線與揀圖方法：`docs/renders/monster_redesign/README.md`
- 未選定前不覆蓋任何素材、不改 Godot。選定後才做 Phase F：final normalize → 寫入 `assets/monsters/` → Godot sprite rig、footprint 碰撞、格仔生成、HP class、精英 overlay、死亡 FX 及驗收。**（Phase F 已完成，見第 8 節）**

---

## 8. Phase F 實作結果與 QA（2026-12-25 完成）

### 8.1 最終資料

- 固定 `TILE_WIDTH = 13.2 / 7 = 1.885714u`；`GridLayout.cols_for_lane(6.6 / 7.92 / 9.24)` = **7 / 8 / 9 欄**，格網置中，左右餘邊 0 / 0.377143u / 0.754286u。怪物世界尺寸不隨擴場改動。
- HP 實際值（`base_hp × hp_multiplier`，再乘 Stage HP 倍率／精英倍率）：

| 怪物 | class | footprint | visual_scale | base_hp | multiplier | 最終基礎 HP | base_color | spawn_weight |
|---|---|---|---|---|---|---|---|---|
| skitter | S | 1×1 | 0.62 | 34 | 0.5 | 17 | `#9B6CFF` | 20 |
| sporeling | S | 1×1 | 0.65 | 34 | 0.5 | 17 | `#9B6CFF` | 22 |
| motejelly | S | 1×1 | 0.58 | 34 | 0.5 | 17 | `#9B6CFF` | 0（只由 GLOAMJELLY 分裂） |
| mireling | M | 1×1 | 1.0 | 34 | 1.0 | 34 | `#9B6CFF` | 62 |
| thorncast | M | 1×1 | 1.0 | 34 | 1.0 | 34 | `#5BE7FF` | 16 |
| brute | L | 2×1 | 1.0 | 34 | 3.0 | 102 | `#FF9A3D` | 7 |
| gloamjelly | L | 2×1 | 1.0 | 34 | 3.0 | 102 | `#9B6CFF` | 14 |
| sporevent | XL | 3×1 | 1.0 | 34 | 4.0 | 136 | `#9B6CFF` | 5 |
| bog_tyrant | MINIBOSS | 3×2 | 1.0 | 34 | 20.0 | 680 | `#FF4F6A` | 0 |
| thorn_oracle | MINIBOSS | 4×2 | 1.0 | 34 | 20.0 | 680 | `#FF4F6A` | 0 |
| gravemaw | BOSS | 6×3 | 1.0 | 490 | 1.0 | 490（Stage 3 ×2.4 = 1176） | `#FF4F6A` | 0 |

- `XXL` 與 class 顏色常數（`normal`、`ranged`、`heavy`、`elite`、`boss`）已預留，但現有 11 隻怪物沒有 XXL 身份。
- `visual_scale` 細怪底座：SKITTER 0.62 格、SPORELING 0.65 格、MOTEJELLY 0.58 格；其餘 1.0 格。所有怪物預留格一律用完整 `footprint_tiles`。
- `spawn_weight` 只作基礎欄位；Stage `enemy_pool` 既有權重 override 不變，Stage 分佈與掉落不變。

### 8.2 實際行為

- **Sprite rig／pivot**：`Enemy._build_sprite_rig()` 建立 `ModelPivot/MonsterSprite`（`Sprite3D` billboard、unshaded、double-sided、alpha cut disabled、linear+mipmaps）；texture 路徑 `res://assets/monsters/monster_{id}_{size_class}.png`，不存在時 fallback 純色 placeholder。`ModelPivot` 在底座中心（Y=0），`_tex_world_w = footprint_tiles.x × visual_scale × TILE_WIDTH ÷ 0.85`，按 texture aspect 算高；sprite 垂直位置令 3% 底部留白貼地（content 底邊 y≈0），`visual_top_y = 0.97 × texture_world_h`。舊 3D 棱柱 builder、`ShapeBody`、`HitOutline` 已移除。
- **碰撞**：`Ball._step_motion()` 用 `HitShape.circle_vs_rect(pos2 - ep, collision_radius, e.hit_half_extents)`；四邊按面法線反彈、角位按最近角 radial normal，位置校正至 `hit_xz + n × (radius + 0.025)`；保留 2.04× 反彈、sub-step、命中冷卻、穿透、消耗、暴擊、擊退。`Enemy.hit_half_extents = footprint_tiles × visual_scale × TILE_WIDTH × 0.5`。`Enemy.hit_polygon_local` 已清空，不再用 `radius`／`hit_size` 作碰撞。
- **格仔生成（預設 scroll mode）**：`StageDirector._spawn_normal()` 用 `GridLayout.find_free_spot(..., max_rows=1)` 在 spawn line 找 free column block（rng 打亂 start columns），無位回傳 false 由 spawn timer 重試；spawn budget 只扣實際生成數。`_update_scroll_formation_queue()` 佇列未出場 entries 以 `x / dist` 計入 `_scroll_reservation_blockers()` 作保留格，普通生成不會佔用；入隊時已扣 budget 並計入 alive cap reserve。
- **格仔隊形**：`_try_start_scroll_formation()` 用 `GridLayout.expand_scroll_grid_group()`；row / block / wedge / side_columns / big_escort / obstacle_mix 全部按格仔預留（已用格不能重用），escort kind 限制 footprint 闊 ≤1 欄，`big_escort` 由 builder 放 L 大怪；entries 按 `dist`（row × tile）再 `x` 排序。`special_formation_count = 5` 以單位格計預算。
- **Boss 入場**：`_spawn_boss()` 先完成 pre-boss 擴場，將 X 對齊 footprint 欄塊中心（例如 GRAVEMAW 6 欄在 9 欄格網 = cols 1–6，中心 x=-0.943u；BOG TYRANT 3 欄在 7 欄網 = 0.0u），若首選 entry row 與 active 怪物重疊，就以 1 tile 步長向上游搵首個無重疊 6×3／4×2／3×2 block（最多 12 步）。
- **分裂／召喚**：GLOAMJELLY 死亡分裂 2 隻 MOTEJELLY、SPOREVENT 生成 SPORELING、Boss 召喚 adds 全部用 `GridLayout.find_free_spots_near()` 找格仔空位（左右優先）；分裂時將屍體位置同 footprint 加入 blockers，不會生成在屍體格上。
- **Scroll 分離**：`CombatScene._separate_enemies()` 在 scroll mode 不改 X；同欄／重疊欄按 z 前後排序，後方怪物推到 `front.z - (front.hz + rear.hz + gap)`，快怪追慢怪只能跟尾，不能穿過。`ScrollManager._carry_enemies()` 容許 bounded staging floor `zmin - 8 × TILE_WIDTH`；fixed mode 保留 legacy `_separate_enemies_fixed()` AABB 分離。
- **精英**：HUD `_draw_elite_overlays()` 在 `_draw()` 畫金邊底座框（跟 `hit_half_extents` 投影四角、`#FFD166` 脈動、「深色外框＋金線＋高光」）＋頭頂小王冠（金填色、深色描邊、粉紅寶石）；純世界錨定 overlay，不改任何 UI panel rect、不放大怪物。`frenzied` / `warded` 原有 `body_color` / `bar_color` 提示保留。
- **血條**：`Hud._draw_enemy_bars()` 只畫攻擊 windup 的 `!` 提示（錨點跟 `visual_top_y`）；普通怪／精英無 overhead HP bar，迷你 Boss／Boss 右側欄不變。
- **動畫**：`_update_visual()` 只用 `_pivot` 位移／縮放；待機／行進浮動＋squash 全部 scale 限 ±5% 內，底座 XZ 與 rotation 不變；攻擊前搖向後縮最多 0.16u（boss）／0.10u、squash + 攻擊圈及 sprite 發光脈動；受擊 `_trigger_flash()` 設 `hit_flash_left = 0.06`，sprite modulate 推白＋短暫 squash，不改 position／footprint；Boss `_phase_glow` + `_core_mat` 保留 phase color，GRAVEMAW 三階段色不變。
- **死亡 FX**：`_die()` 先 emit `died`（`CombatScene._on_enemy_died` 觸發 `Fx.death_burst()`、`Fx.soul_orb()`、`Fx.base_crack()`），再將 `_pivot` 壓扁縮小、sprite 淡出後 `queue_free`；Boss 用 0.42s 大版本。`soul_orb` 上升發光靈魂球、`base_crack` 64×64 鋸齒裂紋 decal 跟 footprint 放大淡出。
- **相容**：`Formation.expand_group()` / `expand_scroll_group()` 保留給 fixed mode 與舊測試；`Enemy` 保留 legacy `radius` / `hit_shape` / `hit_size` 資料欄供舊工具／UI 引用，但碰撞、生成、分離、技能一律用 footprint。`assets/monsters/legacy/procedural_prism/` 保存舊 3D builder 備份。

### 8.3 QA 證據

- 最終 11 怪 + VESPER 同比例對照：`docs/renders/monster_redesign/final/final_monster_lineup.png`
- 混合格仔隊形（Stage 1：7 欄；S/M/遠程/L/XL＋精英列；格網、預留格、實際底座 foot box、精英金邊／王冠）：`docs/renders/monster_redesign/final/qa/01_mixed_formation_grid_7cols.png`
- 迷你 Boss 格仔（Stage 2：8 欄；BOG TYRANT 3×2 + THORN ORACLE 4×2，col 3 留空）：`docs/renders/monster_redesign/final/qa/02_minibosses_grid_8cols.png`
- 最終 Boss 格仔（Stage 3：9 欄；GRAVEMAW 6×3 = cols 1–6）：`docs/renders/monster_redesign/final/qa/03_gravemaw_grid_9cols.png`
- 四邊＋角位反彈 log：`docs/renders/monster_redesign/final/qa/bounce_four_sides.log`（MIRELING M 1×1 half=(0.943,0.943)、BRUTE L 2×1 half=(1.886,0.943)；上下左右＋對角 10/10 PASS；v_in 11.20 → v_out 11.65、每邊 hits=1、HP 34→24.1／102→92.1；高速 36u/s sub-step 不穿透測試 PASS）
- 正常遊戲鏡頭 showcase（scroll 9 張截圖，0 errors）：`docs/renders/monster_redesign/final/qa/showcase/`（精選 01 gameplay、02 obstacles、04 miniboss、05 final boss、08 fixed mode）
- 效能 smoke：`qa_scroll_perf.gd` 240 frames，avg **8.25 ms**、**121.3 FPS**（48 enemies / 8 obstacles / 12 gold / 48 shards / 14 heals，0 errors；Phase F 前 baseline 8.09 ms / 123.6 FPS）。
- 正常啟動 smoke：`godot --headless --path . --quit-after 240` exit 0、0 script errors；`--headless --import` exit 0、0 errors。

### 8.4 測試結果（最終，2026-12-25）

| Suite | Pass | Fail |
|---|---:|---:|
| `test_phase1.gd` | 46 | 0 |
| `test_phase2.gd` | 166 | 0 |
| `test_phase3.gd` | 137 | 0 |
| `test_phase4.gd` | 130 | 0 |
| `test_phase5.gd` | 219 | 0 |
| `test_arena_bounds.gd` | 30 | 0 |
| `test_combat_hud_layout.gd` | 46 | 0 |
| `test_stage_director.gd` | 130 | 0 |
| `test_vesper_facing.gd` | 114 | 0 |
| `test_web_joystick.gd` | 82 | 0 |
| `test_speed_controls.gd` | 60 | 0 |
| `test_scroll_mode.gd` | 301 | 0 |
| `test_cutout_2d.gd` | 323 | 0 |
| `test_scroll_sides.gd` | 14 | 0 |
| `test_ui_skin.gd` | 14 | 0 |
| `test_vesper3d.gd` | 243 | 0 |
| **合共 16 suites** | **2055** | **0** |

- 主 12 suites（Phase F 前 baseline 用的一組）合共 **1461 PASS / 0 FAIL**；玩家相關 suites（`test_vesper_facing`、`test_cutout_2d`、`test_vesper3d`、`test_web_joystick`、`test_speed_controls`、`test_combat_hud_layout`、`test_ui_skin`、`test_scroll_sides`）全數通過。
- `test_scroll_mode.gd` 新增／改寫的 Phase F 驗收包括：`circle_vs_rect` 四邊＋角位＋內外側、tile 1.8857／7-8-9 欄置中、class HP／footprint／visual_scale／base_color／spawn_weight 對表、最終 11 張 sprite texture 路徑與 rig／footprint 自動 fit、`ModelPivot/ShapeBody` 與 `HitOutline` 已移除、mini-boss 3×2/4×2、ball 撞 M/L 四邊反彈與高速不穿透、grid scroll formation 六款 pattern × 三種場地闊度預留格與排序、queued formation cells 不會被普通 spawn 佔用、scroll normal spawn 對齊欄塊＋Z 正確＋無重疊、scroll 分離保留 X＋前後排隊、boss entry 對齊欄塊＋被擋時上游閃避、所有怪物動畫 scale 在 ±5% 內、前搖後縮發光、0.06s 受擊白閃不改位置、死亡 soul orb＋base crack、精英 overlay hook／普通怪無 overhead HP bar。
- 舊 expectation 更新：`test_phase3.gd`（skitter 17、brute 102、split child motejelly 17×0.70、sporevent 生成在 free grid cell）、`test_phase5.gd`（BOG TYRANT 680）、`test_stage_director.gd`（兩隻迷你 Boss 皆 class HP 680、footprint 3×2/4×2）、`test_arena_bounds.gd`（分裂子體／boss 召喚落在無重疊格仔，而非舊圓半徑位置）、`test_scroll_mode.gd`（scroll 分離改為同欄排隊、舊 polygon 測試改 rect footprint 測試）。

### 8.5 已知備註

- 最終圖目前是「最適合 85% 闊 fit」推薦選擇，不是用戶逐隻點名；如要換某隻候選，只需在 `finalize_monster_sprites.py` 更新 pick、重跑 normalize 覆蓋 `assets/monsters/` 同名 PNG，再跑 `--import`（不用改任何 code）。
- 格仔流程只用於預設 scroll mode 與新 helper；fixed mode 保留 legacy 生成與舊分離相容（`test_scroll_mode` 的 fixed-mode 測試通過）。
- `test_phase3/5`、`test_stage_director`、`test_arena_bounds` 的舊名稱／assertion 有更新以反映新規格；武器／技能／Boss 階段／掉落流程本身沒有改。
- 本輪沒有 commit／push／deploy；工作區其他未提交修改（例如 `scripts/combat/arena_builder.gd` 的既有改動）沒有被覆蓋或重置。
