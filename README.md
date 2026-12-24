# LANTERN BELOW — 2.5D 地牢戰鬥 Prototype

## ▶ 立即試玩（Browser Web Build）

### **https://jksiuwu-ai.github.io/lantern-below/**

> 用桌面或手機瀏覽器（Chrome / Edge / Firefox / Safari，支援 WebGL 2）打開上面條 link 即可遊玩，無需安裝。  
> **Web 版左下角新增咗原創 pixel 虛擬操控桿**：用手指拖（支援觸控）或者滑鼠按住拖動嚟左右移動角色；鍵盤 `A / D` 仍然有效。`Space` Nova Ward、`P / Esc` 暫停、`R` 重開（流動裝置暫時用操控桿移動，Nova / 暫停仍需鍵盤）。

### Web 虛擬操控桿（左下角）

![Web virtual joystick](docs/preview_web_joystick.png)

- 只會喺 Web build 出現（`OS.has_feature("web")`）；原生 Godot 版本維持鍵盤操作，唔會阻住 HUD。
- 位置：左下角、Nova Ward 卡片正上方；4px pixel disc 風格，金色符文外圈 + 青色菱形 knob。
- 操作：按住圓盤／左右箭咀範圍（半徑 82px）拖動；X 軸映射成 `[-1, 1]` analog 移動（14% deadzone、38px 最大行程），玩家速度按推桿幅度比例變化。
- 支援 **觸控**（`InputEventScreenTouch` / `ScreenDrag`，以 pointer index 追蹤，唔怕第二隻手指干擾）同 **滑鼠拖拽**（`InputEventMouseButton` / `MouseMotion`）。
- 放手、暫停、Game Over / Victory、視窗失焦都會自動歸零；Push 到左右邊界時角色會 clamp 喺 lane 內（x = ±3.65）。

原創 Godot 4.8（GDScript、Compatibility renderer）prototype：玩法平面係 2D，但場景、角色、波、特效全部用真 3D low-poly 幾何 + 程式生成 pixel 貼圖製作。
本項目冇下載任何外部素材、冇 addon、冇 plugin、冇 C#；所有模型、貼圖、UI 字型、音效都係專案內原創生成。

![Wave 01 banner](docs/preview_banner.png)

| 真實戰鬥 | Boss 波 |
| --- | --- |
| ![Combat](docs/preview_combat.png) | ![Boss](docs/preview_boss.png) |
| **Nova Ward** | **Victory 結算** |
| ![Nova](docs/preview_nova.png) | ![Victory](docs/preview_victory.png) |

> 以上全部係專案實際運行時擷取嘅 1280×720 畫面（無後製、無外部素材）。

## 快速開始

- **直接玩**：https://jksiuwu-ai.github.io/lantern-below/
- **GitHub repo**：https://github.com/jksiuwu-ai/lantern-below
- 用 Godot 4.8 開啟 `C:\Users\user\lantern-below\project.godot`
- 或者命令列：`Godot_v4.8-stable_win64.exe --path C:\Users\user\lantern-below`
- 主場景：`res://scenes/combat/combat_scene.tscn`

### 重新匯出 Web build

```powershell
$godot = "D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path "C:\Users\user\lantern-below" --export-release "Web" "build/web/index.html"
# 然後將 build/web/* 同 .nojekyll 推上 gh-pages branch（GitHub Pages: gh-pages / root）
```

### 操作

| 按鍵 / 控制 | 功能 |
| --- | --- |
| **左下角虛擬操控桿**（Web 限定，觸控 / 滑鼠拖） | 左右移動 Orbwarden（analog，有 deadzone） |
| `A` / `D` 或 `←` / `→` | 左右移動 Orbwarden（鍵盤，所有版本） |
| `Space` | Nova Ward：圓形衝擊波，範圍傷害 + 擊退 + 打斷敵人攻擊（冷卻 7 秒） |
| `P` / `Esc` | 暫停 / 繼續 |
| `R` | 暫停時重新開始；Game Over / Victory 畫面重新開始 |

## 玩法一覽

- **接波（Relay）**：4 粒法球（Sunstone / Frostpearl / Cinderball / Stormglass）會自動由玩家位置射向最接近防線的敵人，撞牆、撞頂閘、撞敵人後反彈。
- 法球由上方回落越過防線時，只要玩家企喺法球嘅落點（腳下青色符文圈半徑 1.32 units，實際判定 +0.06 容錯）就可以**接住**，0.2 秒後再發射；接唔到就要等 1.25 秒。接住會 +5 分同觸發「CAUGHT!」提示。
- 敵人由 `z = -13.5` 嘅裂隙閘出現，行向 `z = +4.5` 嘅玩家；埋身後會企定、顯示地面紅色攻擊圈並蓄力，然後造成傷害。
- **6 個手砌波次**（約 2 分鐘一局）：
  1. Mireling Scouts — 8 × Mireling
  2. Skitter Swarm — 8 × Skitter + 5 × Mireling
  3. Stonebrute March — 2 × Stonebrute + 6 × Skitter + 6 × Mireling
  4. Twin Tides — 8 × Mireling + 8 × Skitter + 3 × Stonebrute
  5. The Crimson Press — 4 × Stonebrute + 10 × Skitter + 8 × Mireling
  6. **Gravemaw** — Boss（490 HP）+ 6 × Mireling + 2 × Stonebrute
- 每清一波：+100 × 波次分數、玩家回復 8 HP；第 6 波後進入 Victory 結算，並有分數獎勵。
- 最佳分數 / 最佳波次會儲存在 `user://lantern_below.cfg`。

### 法球

| 法球 | 傷害 | 速度 | 特性 |
| --- | --- | --- | --- |
| **Sunstone**（金黃） | 20 | 11.2 | 穩定單體，擊退較強 |
| **Frostpearl**（冰藍） | 14 | 12.1 | 命中令敵人減速 45%，持續 2.25 秒（Boss 只減 18%） |
| **Cinderball**（橙紅） | 16 | 10.7 | 命中產生半徑 1.85 濺射，周圍敵人受 50% 傷害 |
| **Stormglass**（青檸） | 12 | 12.9 | 命中後閃電連鎖 2 個額外目標（65% / 49% 遞減） |

### 敵人

| 敵人 | HP | 速度 | 近戰傷害 | 特徵 |
| --- | --- | --- | --- | --- |
| **Mireling**（綠） | 34 | 1.12 | 6 | 基礎沼澤小怪，跳跳下 |
| **Skitter**（桃紅） | 22 | 1.85 | 5 | 極快，血薄，成群衝鋒 |
| **Stonebrute**（紫藍 + 橙核） | 108 | 0.78 | 13 | 重甲石魔，擊退抗性 50%，蓄力較長 |
| **Gravemaw**（Boss，紫紅） | 490 | 0.68 | 20 | 巨型角骨魔像，中央熔核，蓄力重擊 |

## 場景與美術（全部原創 placeholder）

- **真 3D 場景**：XZ 戰鬥平面、Y 高度；9 units 闊中央石板通道（X = −4.5 … +4.5，Z = −19.5 … +12.5），左右係 3 層鋸齒狀 low-poly 岩石懸崖（SurfaceTool 即時生成、非均勻柱體、苔蘚山頂、碎石）。
- **自訂 pixel 貼圖**：全部由 `scripts/combat/pixel_art.gd` 即時生成（32×32 石板 / 中央石板 / 岩石 / 16×16 石磚 / 法球漩渦 / 火焰 / 符文圈 / 光暈 / 粒子 / 旗幟等），3D 用 nearest + mipmap，Canvas 用 nearest。
- **燈光**：冷色月光 DirectionalLight3D（實時陰影）+ 6 個閃爍暖色火盆 OmniLight + 青/紫水晶光 + 裂隙閘紫光 + 法球/角色動態光；Environment 內建 Filmic tonemap、Glow、Fog、對比/飽和調整。
- **原創角色**：Orbwarden（斗篷、金肩甲、背部提燈、青焰法杖）、4 種敵人、4 種法球（帶軌道符文環 + 晶刺）；全部用 primitive / 自砌材質係 `_ready()` 內組裝。
- **場景道具**：裂隙閘（Rift Eye 中央漂浮旋轉紫晶、兩支符文柱、生成法陣）、火盆、破柱、旗幟、青/紫水晶簇、浮塵、餘燼、法球拖尾、衝擊波圈、連鎖閃電、傷害數字、粒子爆裂。
- **HUD**：完全用 `Control._draw()` + 原創 5×7 pixel font（`pixel_font.gd`）绘制，無外部字型/圖片；包含 HP、分數/最佳、波次、Boss 血條、Nova 冷卻、4 格法球 relay 狀態、操作提示、波次橫幅、Pause / Game Over / Victory 結算畫面。Vignette / 受擊紅屏 / 低血脈衝由 `shaders/vignette.gdshader` 處理。
- **音效**：`scripts/combat/sfx.gd` 即時合成 16-bit PCM 晶片音效（命中、反彈、接球、Nova、受傷、擊殺、Boss 咆哮、波次開始/完成、勝利/失敗）；無任何音訊檔。

### 鏡頭

- Camera3D 位置固定 `(0, 17, 11)`，rotation 固定 `(-52.3°, 0, 0)`，**唔會旋轉**；只會喺命中 / Nova 時加極輕微位置 offset 震動（最多約 0.08 world units，1.9/s 衰減），唔影響瞄準。
- 為咗同時清楚看到 `z = +4.5` 玩家、整條 9 units 通道、`z = −13.5` 出生點同頂部裂隙閘，實際用 **FOV 52°、望向 (0, 0, ≈ −2.15)**；如果照字面用 FOV 35° + 望向 (0, 0, −3.5)，玩家會跌出畫面下方（投影 NDC y ≈ −1.1），所以按「玩家、通道、出生位置都要睇得清楚」嘅原則調整。
- 16:9 下安全區：玩家基地約 y = 583px、出生點約 y = 127px；底部 HUD 由 y = 640px 開始。

## 專案結構

```text
project.godot                              Compatibility, 1280x720, canvas_items, keep
export_presets.cfg                        Web 匯出預設（single-threaded，無需 COOP/COEP header）
icon.svg                                   原創 lantern-diamond app icon / favicon
scenes/combat/combat_scene.tscn            主場景（節點結構跟足要求）
scenes/combat/player.tscn
scenes/combat/enemy.tscn
scenes/combat/ball.tscn
scripts/combat/combat_scene.gd             波次、法球發射/命中、元素效果、分數、鏡頭震動
scripts/combat/arena_builder.gd            程式生成地板、懸崖、裂隙閘、火盆、廢墟、旗幟、水晶、氣氛粒子
scripts/combat/player.gd                   Orbwarden 模型、移動、接球圈、Nova、受傷/死亡
scripts/combat/enemy.gd                    4 種敵人模型 + 行為 + 蓄力攻擊 + 減速/擊退
scripts/combat/ball.gd                     4 種法球模型、XZ 物理反彈、碰撞、接球判定、拖尾
scripts/combat/hud.gd                      pixel HUD、世界血條/傷害字、橫幅、Pause/結算、按鍵
scripts/combat/pixel_art.gd                即時生成 pixel 貼圖 / 材質 / 網格 helper
scripts/combat/pixel_font.gd               原創 5×7 pixel 字型繪製
scripts/combat/fx.gd                       粒子爆裂、衝擊波圈、閃電、光暈、傳送門
scripts/combat/sfx.gd                      即時合成音效 bank + 播放池
shaders/vignette.gdshader                  邊緣暗角 / 受擊紅屏 / 低血警告
tools/                                     QA 自動化測試（唔影響遊戲運行）
docs/                                      README 截圖（`.gdignore` 防止被 Godot 匯入）
```

主場景節點：`CombatScene (Node3D)` → `WorldEnvironment`、`DirectionalLight3D`、`Camera3D`、`Arena (Node3D)`、`Player`、`Enemies (Node3D)`、`Balls (Node3D)`、`Effects (Node3D)`、`HUD (CanvasLayer)`（內含 `Vignette`、`HudView`）。

## 設定

- Renderer：`gl_compatibility`（desktop / mobile / web 都係）
- Viewport：1280×720；window override 1280×720
- Stretch：`canvas_items`；Aspect：`keep`
- 語言：100% GDScript
- 無 autoload、無 addon、無 plugin、無外部依賴

## QA / 測試工具

`tools/` 內嘅 SceneTree script 可以直接用 Godot 執行（只供測試，唔係遊戲必需）：

```powershell
$godot = "D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
$proj  = "C:\Users\user\lantern-below"

# 1) 真實 rendered 截圖（0.45s / 1.6s / 3.4s / 6.2s / 9.5s）
& $godot --path $proj --resolution 1280x720 --script res://tools/capture.gd -- C:\temp\shots

# 2) 自動操作 bot 打完整 6 波（接球、Nova、Boss）＋截圖
& $godot --path $proj --resolution 1280x720 --script res://tools/playtest.gd -- --out=C:\temp\playtest --speed=3.0

# 3) 直接跳去 Boss 波 / Nova / Game Over / R 重開 / Pause+R 重開 測試
& $godot --path $proj --resolution 1280x720 --script res://tools/states.gd -- C:\temp\states

# 4) 鍵盤輸入 polling（A/D/Space）＋自然近戰受傷測試
& $godot --path $proj --resolution 1280x720 --script res://tools/input_melee_test.gd
```

最近一次測試結果：
- 自動 bot 完整通關：`state=victory wave=6 score=5059 kills=85 catches=157 misses=37 hp=100 elapsed=124.7s`（3× 速度模擬，全部 6 波 + Boss + pause 測試通過）。
- `INPUT_TEST moved_right=true moved_left=true nova_ok=true`；`MELEE_TEST hp_before=100 hp_after=94 took_damage=true`。
- `RESTART_TEST ok=true`；`PAUSE_RESTART_TEST paused=true ok=true`。
- 全部 rendered 測試用 Godot 4.8 Compatibility / OpenGL 3.3 (NVIDIA) 截圖確認；headless `--import` 無 parse error。
- Web build 已部署到 GitHub Pages 並用 headless Chromium（WebGL 2 / SwiftShader）實測：`https://jksiuwu-ai.github.io/lantern-below/` 成功載入 1280×720 canvas、無 console / page error；以真實鍵盤事件 `KeyD` 移動同 `Space` 觸發 Nova Ward 成功。
- **Web 操控桿實測**：Playwright 以真實滑鼠按住 joystick 拖去右邊 / 左邊，角色分別移到 lane 最右（~x 795px）同最左（~x 485px），放手後即停；再以 CDP `Input.dispatchTouchEvent` 模擬觸控拖動，角色同樣移到右邊、knob 跟手、放手歸中，無 console / page error。
- 測試後已清除 `user://lantern_below.cfg`，第一次打開會由 BEST 000000 / WAVE 01 開始。

## 目前限制 / 之後可以加

- 一局 6 波、約 2 分鐘；未有局內升級選球 / meta progression / 多角色。
- 只支援鍵盤 + Web 左下虛擬操控桿（移動）；未有手掣、觸控 Nova / 暫停按鈕或陀螺儀控制；renderer 同解像度設定已為之後 Web / Mobile / Steam 匯出做好準備。
- 音效係即時合成 placeholder，冇背景音樂。
- 全部美術係原創 placeholder，並冇複製任何原作素材、角色、名稱或 logo。
