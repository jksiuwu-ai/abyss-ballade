# Demon Girl 3D Rebuild — Phase 1 設計與技術規格（2026-12-24）

> **2026-12-25 實作結果（Phase 0–6 第一版已完成，未 commit）**：最終帳面數字（頭髮第二輪升級後）— HD LOD **91,206 tris**（48,262 verts，GLB 3.27 MB；Hair 佔 30,856 tris／77 條髮片＋髮絲）、Web LOD **27,163 tris**（15,589 verts，GLB 1.19 MB，Decimate collapse）；**43 骨**（比本規格草稿多 `toe_L/R`、`ribbon_front/back` 等）、**4 clips**（idle 72f / run 20f / cast 27f / hit 15f @30fps）、**11 材質**、`tools/blender/vesper3d/` 生成器＋`scripts/combat/vesper3d/vesper3d_model.gd`＋cel／outline shaders 已接入；F6 = 新 3D ↔ 2D v2；Web export 成功。最終報告見 `docs/reference/demon_girl_3d_report.md`。**貼圖**：本版以 vertex colour 多層上色＋cel shader 為主，4K UV atlas／normal map 未做（列入下一階段）。

## 0. 參考來源與優先次序

| 編號 | 檔案 | 內容 | 用途 |
| --- | --- | --- | --- |
| REF-A | `docs/reference/demon_girl_turnaround_sheet.png` | 第一張 2000×2000 Nano Banana 3 六格 turnaround（2D v2 runtime 所用） | 設計基準（v2 2D 已接入遊戲） |
| REF-B | `docs/reference/demon_girl_turnaround_3d_ref.png` | 用戶 2026-12-24 上傳嘅第二張 2000×2000 六格 turnaround（`Character_back_view_illustration_93bdb215.png`） | 3D 建模補充參考：正面全身最乾淨、背面細節清楚 |
| 舊 3D | `docs/renders/demon_girl/phase_b/*.png` | 舊 procedural phase B（42.6k tris、10 objects、無骨架／無動畫） | 只用來對照比例／作 fallback，不作最終品質基準 |

兩張 sheet 設計一致（同一角色、同一服裝、同一法杖手）；REF-B 的正面／背面用作建模近鏡校對。**兩張都只作參考，唔會被複製入 build。**

## 1. 角色設計拆件規格（來自 REF-A / REF-B）

### 頭部／臉
- 2.5 頭身 Q 版：頭（連髮）約佔全高 46%，軀幹＋腿約 54%。
- 大紫眼：上深紫羅蘭 → 下亮紫漸層、深色瞳孔、兩個白色高光、粗上眼線＋外眼角上挑、下眼線淡、細眉；腮紅、小鼻、小微笑嘴。
- 瀏海：齊瀏海分束（中間微開）、兩側鬢髮長至胸；後髮長至腰下，尾端尖束，內層帶紫粉 sheen；頭頂灰紫高光帶。
- 紫角×2：由頭頂兩側向外上彎，根部深紫、尖端亮紫，表面高光條。

### 服裝
- 露肩深灰紫連身裙：胸口抽褶、正面束腰面板＋交叉綁帶、黑色腰封＋前蝴蝶結（長飄帶）。
- 背面：後頸黑色蝴蝶結＋長尾、背部束腰面板＋交叉綁帶、腰後大蝴蝶結＋長尾；露背／露肩皮膚。
- 袖：off-shoulder 泡袖＋大鐘形袖（喇叭袖口），紫內襯。
- 裙：兩層荷葉邊百褶傘裙（上層短、下層 ruffled），左右不對稱長垂片（到膝上）＋各掛一個十字架吊飾（金屬鏈）。
- 腿：絕對領域皮膚帶＋大腿襪（深灰透膚感、襪口稍淺）；厚底黑色短靴：翻折靴口、腳踝扣帶×2（金屬扣）、厚 platform 底、圓頭。

### 法杖
- 右手（角色右手＝+X；正面在畫面左、背面在畫面右）握杖，杖身近黑、微斜、底部矛尖。
- 杖頭：大彎爪／新月形黑爪包住洋紅光球，另一側小爪、下方粉紅菱形寶石；光球徑約 0.19 單位、自發光；握把上下有竹節狀環。

### 翼
- 背後肩胛位置生出小型蝙蝠翼×2：主臂→腕關節（帶小爪）→放射指骨，翼膜扇形帶 scallop 邊，深梅紫→暖紫紅漸層、邊緣較亮；翼骨深色帶高光邊。

## 2. 世界尺度（Blender 單位）

- 面向 **+Y**（glTF 匯出 Y-up 後 Godot 面向 **-Z**，與玩家 forward 一致）；+X = 角色右側（正面望落係畫面左）。
- 腳底 z=0；頭頂（頭髮）z≈3.35；角尖 z≈3.78；總高 ≈3.78。
- Godot 顯示時目標視覺高 ≈3.90（與 2D v2 `CUTOUT_WORLD_HEIGHT` 一致），由 Player 的 model scale 微調（≈1.032）。
- 頭中心 (0, 0.02, 2.58)，頭半徑 (0.70, 0.62, 0.66)。
- 肩 z≈1.68、腰 z≈1.32、裙擺上層 z≈0.92、下層 z≈0.80、長垂片 z≈0.58；膝 z≈0.70、靴口 z≈0.40、腳底 z=0。
- 法杖：底 (0.52, 0.20, 0.02) → 杖頭 orb 中心 ≈ (1.02, 0.16, 2.62)。

## 3. 調色板（由 REF-A/B 目測＋取樣；實際數值寫入 `tools/blender/vesper3d/config.py`）

| 類別 | 主色 | 陰影 | 亮部／點綴 |
| --- | --- | --- | --- |
| 頭髮 | `#1B1724` | `#0E0B14` | 高光帶 `#6F6985` / `#9891AE`；內層紫 `#4B2E6E` → `#8C4C93` |
| 皮膚 | `#FFE7DC` | `#F4C3B4` / `#E7A99C` | 腮紅 `#F59AAE`；唇 `#A2455E` |
| 角 | 根 `#3D1C82` | 中 `#5A28C8` | 尖 `#9B63FF` / 高光 `#C9A6FF` |
| 裙／袖 | `#4B4159` | `#2B2537` / `#1D1926` | 荷葉邊 `#62546F` / 高光 `#7A6A8B`；內襯 `#3A2A52` |
| 蝴蝶結／腰封／帶 | `#1C1723` | `#0F0C14` | 高光 `#3A3148` |
| 大腿襪 | `#2C242C` | `#18141B` | 透膚高光 `#4A3B45`；襪口 `#4A3C43` |
| 靴／皮革 | `#16131A` | `#0B090E` | 高光 `#3B3447`；金屬扣 `#9B8CAE` / 亮 `#D6C9EA` |
| 翼膜 | 根 `#36202E` | 中 `#5A3145` | 邊 `#81495E` / 透光 `#A05C6E` |
| 翼骨 | `#1C1422` | — | 高光 `#4A3A58` |
| 光球 | 外 `#FF4FE6` | 深 `#B02CCF` | 核心／高光 `#FFD6FF`、`#FFFFFF` |
| 寶石 | `#FF4FB8` | `#B1267F` | 高光 `#FFB3E3` |
| 眼 | 上 `#3B1B78` | 瞳孔 `#1E0F3F` | 下 `#B27CFF`、`#E3CCFF` 高光 |

## 4. 材質清單（glTF 匯出用 Principled；Godot cel shader 重套）

| 材質名 | 用途 | Godot 額外參數 |
| --- | --- | --- |
| `M_Skin` | 頭／身／手／腿皮膚 | 3 階 toon、低 gloss、細 rim |
| `M_Hair` | 頭髮 | toon＋沿髮絲方向的柔和高光帶（vertex color 已帶高光帶） |
| `M_Horn` | 角 | toon＋強 rim＋尖端 boost |
| `M_Dress` | 裙、袖、束腰 | toon＋布料微紋理（shader noise）＋rim |
| `M_Ribbon` | 蝴蝶結、腰封、帶、襪 | toon |
| `M_Leather` | 靴 | toon＋較高 specular＋rim |
| `M_Metal` | 扣、鏈、十字架 | toon＋金屬高光 |
| `M_Wing` | 翼膜 | toon＋背光透紅（rim 偏粉） |
| `M_Eye` | 眼白／虹膜／高光等 | 較平光（低陰影）＋高光點自發光 |
| `M_Orb` | 法杖光球 | emission 2.4×、fresnel rim、pulse（`orb` 骨） |
| `M_Gem` | 寶石、小飾 | emission 1.6× |

Vertex color（`COLOR_0`）乘落 base color，用嚟做漸層、fold shading、高光帶、AO 感；因此每個部位唔止單色。

## 5. 部件清單（獨立 MeshAcc → 獨立 mesh objects，方便拆件／debug）

`Head`（頭＋臉 decals）、`Hair`（帽＋瀏海＋側髮＋後髮）、`Horns`、`Body`（頸／身／手臂／手）、`Dress`（上身、裙、垂片、腰封、蝴蝶結、荷葉邊）、`Sleeves`、`Legs`（腿＋襪）、`Boots`、`Wings`、`Staff`（杖身＋爪＋orb＋寶石）、`Accessories`（頸繩、束腰綁帶、十字架、鏈、扣）。

## 6. 骨架（Blender Armature：`Vesper3DRig`）

- 核心：`root` → `hips` → `spine` → `chest` → `neck` → `head`
- 手臂：`chest` → `upper_arm_L/R` → `forearm_L/R` → `hand_L/R`（右手 parent 埋 `staff` → `orb`）
- 腿：`hips` → `thigh_L/R` → `shin_L/R` → `foot_L/R` → `toe_L/R`
- 次級：`hair_back_C/L/R`、`hair_side_L/R`、`hair_bang_L/R`（全部 parent `head`）；`wing_L/R`（parent `chest`，各 2 段：`wing_L`→`wing_L_tip`）；`skirt_f_L/R`、`skirt_s_L/R`、`skirt_b_L/R`、`drape_L/R`（parent `hips`）；`ribbon_chest`（parent `chest`）、`ribbon_back`（parent `hips`）。
- 每個 vertex 最多 4 個 influences、weights normalized（Blender 自動 normalize；匯出 glTF 保持 4 joints）。
- 腿／手用「分件權重」：大腿襪→thigh，膝以下→shin，腳掌→foot/toe；裙按角度 sector＋高度 blend；頭髮由 head 根過渡去 hair 骨尾。

## 7. 動畫（30 fps，glTF actions）

| 名稱 | 長度 | Loop | 內容 |
| --- | --- | --- | --- |
| `idle` | 72 frames (2.4 s) | 是 | 呼吸（hips/spine/chest 微起落）、頭微側、手臂微擺、翼慢開合、頭髮／裙尾微飄、orb 脈動 0.95–1.07、法杖微晃 |
| `run` | 20 frames (0.667 s) | 是 | 4-phase 跑步（contact/down/passing/up）：hips 上下＋前傾、thigh ±34°、shin 屈膝、foot 蹬地、左臂擺動、右臂持杖穩定、後髮／裙／翼向後飄、orb pulse |
| `cast` | 27 frames (0.9 s) | 否 | 舉杖前推、身體後仰再前傾、翼張開、orb scale 1.0→1.45→1.0、裙髮反應 |
| `hit` | 15 frames (0.5 s) | 否 | 身體後仰、頭回彈、髮裙甩動、orb 縮暗、回復 |

Godot 以 `AnimationPlayer` 切換：移動 → `run`（速度可調），停止 → `idle`；`cast_nova()` → `cast`；`apply_damage()` → `hit`。

## 8. LOD 與 Desktop / Web

| 版本 | 目標 tris | 內容 | 檔案 |
| --- | --- | --- | --- |
| HD（Desktop） | 55k–75k | 高分段數、完整細節（鏈節、lace、ruffle） | `assets/characters/demon_girl/vesper3d/vesper3d_hd.glb` |
| Web | 18k–26k | segment scale ×0.55、去掉極細 chain/lace 細節、保留輪廓／主要部件／材質／同一骨架與動畫 | `assets/characters/demon_girl/vesper3d/vesper3d_web.glb` |

- 貼圖：如 runtime 負擔可接受，HD 用 4K 程序生成 detail/normal、Web 用 2K；若用 vertex-color 為主，貼圖只作細節疊加。
- Web build 用 `OS.has_feature("web")` 選 `vesper3d_web.glb`，Desktop 選 HD。

## 9. Godot 接入

- 新增 `scripts/combat/vesper3d/vesper3d_model.gd`（封裝 GLB 載入、cel shader 套用、AnimationPlayer 控制、orb 光、輪廓）＋ `shaders/vesper3d_cel.gdshader`＋`shaders/vesper3d_outline.gdshader`。
- `Player`：預設視覺 = **新 3D HD／Web**；**F6** = 新 3D ↔ 2D v2 cutout；舊 procedural 3D Vesper 只留作 code fallback（`MODEL_VESPER` legacy 常量，唔再係 F6 一員）。Rapidist／Piercer 照舊 legacy Orbwarden。
- Gameplay（移動、碰撞、射速、球速、aim clamp ±72°、F1–F5/F7–F9、HUD）完全不變。
- 方向：新 3D 模型放喺 `_pivot`（跟 `_facing_yaw` 平滑面向 `aim_dir`）；run 動畫跟移動；cast／hit 由原有 hooks 觸發。
- 效能：GL Compatibility renderer、cel shader 用 unshaded + 手動 3 光源（唔靠 engine light loop），outline 用 inverted hull next_pass；Web 版加 LOD 切換。

## 10. 驗收標準

1. 真 3D：有 Skeleton3D＋skinned MeshInstance3D＋4 個動畫 clips；可任意角度旋轉、有真 depth、真影子。
2. 視覺：頭身比、臉、髮、角、翼、裙、襪、靴、法杖爪＋orb＋寶石、蝴蝶結、十字架齊全；無穿模、無斷裂、無多餘平面。
3. 動作：idle/run/cast/hit 流暢；run 左／右腳有清晰交替、腳唔滑；頭髮／翼／裙有次級擺動。
4. F6：新 3D ↔ 2D v2 即時切換；2D v2 原有效果不退化；舊 legacy 3D 作 fallback 仍可載入。
5. 效能：1280×720 下 3D HD 與 2D v2 比較 frame time 實測；Web LOD 有獨立 GLB 同測試。
6. 所有舊 gates 全綠 + 新 `test_vesper3d` gate。
