# Scroll-mode Side Scenery v2 — Overlap Fix, Richer Landmarks & Colour

範圍：只改卷軸模式左右場景。固定模式、玩法、碰撞、camera、arena 闊度、scroll 速度、出生／離場線、UI、敵人全部無改。

## 1. 重疊修正

捲軸模式現在有清楚、唔互穿的水平支撐帶：

| 區域 | X 範圍（絕對值） | 支撐高度 | 用途 |
|---|---:|---:|---|
| 內側 apron | 6.80–7.80 | y=0 | 矮牆、石甕／木箱、碎石、火盆、短柱、旗杆 |
| 內崖平台 | 7.80–12.10 | y=1.30 | 主地標、雕像、祭壇、方尖碑、肋骨拱、晶洞 |
| 外崖平台 | 12.10–16.80 | y=2.20 | 外側崖柱列、斷橋後段 |
| 遠景 | x > 16.8 | — | 0.22x 視差遠塔／巨拱 |

- 地標全部由 **y=1.30 平台頂** 起，唔再插入實心崖壁平台。
- 每個 tile 每邊預留 **Hero Bay**（`z = hz ± 2.10`）：
  - 兩根內崖柱只放喺 bay 外側，z 完全唔重疊；半徑 0.76–0.94，尺寸自動避開 tile 邊界。
  - 外崖柱 3 根固定 z = -3.15 / 0 / +3.15，柱距大於直徑；內緣 x ≥ 12.25。
  - 遠崖柱 x > 16.8，同平台地標分離。
- apron 物件用固定預留位：高 props 在 `z = ±3.55`，矮牆 `z = ±1.45`，碎石 `z = ±2.48`，中心雜物 `z = 0`，藤蔓 `z = ±2.88`；所有 X/Z 範圍互不重疊。
- 所有新地標幾何再按 bay 逐件收細／移正，唔會同平台邊 lip、崖柱或 banner 相交。

## 2. 更豐富內容

- **7 款 tile 側邊組合**（7 塊 tile 每塊唔同）。
- **7 類大型地標**（左右偏移 3，同一 tile 兩邊不同）：
  1. 斷裂守護巨像（青綠眼＋金冠）
  2. 深淵巨獸肋骨拱（4 根肋骨，部分斷裂＋脊骨尖刺）
  3. 破損引水道／拱橋（雙橋墩、破裂拱券、吊旗）
  4. 鎖鏈祭壇（四柱、祭台、可擺吊燈籠、雙旗）
  5. 晶洞方尖碑（傾斜大晶柱、碎環座、發光符文）
  6. 崖邊巨獸頭骨（象牙色顱骨、彎角、齒列、發光眼窩）
  7. 破裂鐘樓（雙柱＋斷樑、青銅鐘、燈籠、外側懸旗）
- 每邊 apron 加矮牆（2 段）、碎石、中心石甕／木箱／小祭台／雕像碎片、攀爬藤蔓。
- 平台邊沿加苔蘚／金邊唇線，崖壁正面加金／青綠／紫色符文嵌條。
- 遠景層加 2 座塔樓剪影／側、部分巨型獸骨拱、每側塔頂彩色光球（青綠、紫、金、洋紅輪替）。
- 四組場邊粒子：左右各一組冷色 mote＋一組暖色／洋紅 ember，全部限定 `|x| ≥ 7.3` 場邊。
- 新增 4 個細範圍 OmniLight（祭壇吊燈籠 ×2、鐘樓暖光 ×2，無 shadow，range 4.6–4.8）改善暖光層次。

## 3. 色彩提升

- 石件改暖紫灰／亮紫高光／深紫藍陰影（`0.52,0.46,0.72` / `0.80,0.71,0.94` / `0.27,0.24,0.48`）。
- 骨件改象牙／亮米白；金飾改飽和金橙；苔蘚改翠綠；木件改暖棕。
- 水晶三色：青綠、紫、洋紅；glow billboard 同色，符文有青綠＋金＋紫。
- 旗幟三色：原有青綠旗、紫焰旗、金橙旗。
- 崖柱頂帽改苔綠、柱身改紫藍高光，fog 下仍有明顯層次。
- 遠景塔樓用暖紫藍漸層，加彩色光球點綴。

## 4. 驗收

- `test_scroll_sides.gd`：**14 / 14 PASS**
  - 7 tile pool、near parallax 7、far parallax 7、7 variants
  - 支撐帶常數正確、merged batch 唔會越過中线
  - 14 個 SideBatch；新幾何全部在 lane 外（min |x| 7.156）
  - 無 physics collision、無 FogCurtain、ScrollEnergyWall 零子節點
  - 遠景 60 秒 wrap 正常；lantern 2、banner 19；4 個場邊 emitter
- 其他測試：
  - phase1 46、phase2 166、phase3 137、phase4 130、phase5 219、arena_bounds 30、combat_hud_layout 46、stage_director 130、vesper_facing 114、web_joystick 82、speed_controls 60、ui_skin 14：全部 PASS
  - `test_scroll_mode.gd`：298/300；2 個失敗係工作區並行新增的無關測試（`queued_formations_fill_reserved_cells_without_overlap`、`death_spawns_soul_orb_and_base_crack_and_culls_enemy`），唔涉及 arena/scenery。
- `--headless --import`：exit 0、0 errors
- Windowed scroll smoke：exit 0、0 errors
- `qa_scroll_showcase.gd`：9 張、0 errors
- `qa_scroll_perf.gd`（48 enemies + 8 obstacles + pickups）：**6.77–6.79 ms/frame、147.3–147.6 FPS**（比 v1 更快）

## 5. 截圖

- Before（`--baseline` 隱藏新側景）：`docs/arena_sides/before/`
- After：`docs/arena_sides/after/`（00–05 六次位移覆蓋 7 款組合；06/07 為 1.2x／1.4x 場地＋HUD）
- 正常 gameplay showcase：`docs/arena_sides/showcase/`
- v1 對照：`docs/arena_sides/v1_after/`
- 測試 logs：`docs/arena_sides/test_logs/`

未 commit、未 push。
