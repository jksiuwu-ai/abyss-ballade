# 寫實 PBR 環境 + CC0 真實素材重製（2026-12-26）

狀態：已完成，未 commit。依據 2026-12-26 確認：**寫實 PBR 環境**（取代之前的動漫程序地板）、**VFX 貼圖一齊換 CC0**（telegraph／瞄準線保持清晰程序繪製）、**長期 CC0-first 規則**。

## 1. CC0 素材管線（`tools/cc0/`）
- `tools/cc0/manifest.json`：18 套 ambientCG 1K PBR 材質 + Kenney Particle Pack（OpenGameArt CC0 鏡像），全部 CC0-1.0，記錄 asset id／來源頁／作者／用途備註。
- `tools/cc0/fetch_assets.py`：下載 zip → 抽取 `Color→albedo.jpg`、`NormalGL→normal.jpg`、`Roughness→roughness.jpg`、`AmbientOcclusion→ao.jpg`、`Metalness→metalness.jpg`（如有）→ 縮至 ≤1024 JPG 儲存 `assets/cc0/textures/<id>/`；Kenney 抽 62 張指定 PNG + `LICENSE.txt` 到 `assets/cc0/vfx/kenney/`；寫出 `assets/cc0/credits.json`（URL／作者／CC0-1.0／sha256）。快取 `tools/cc0/_cache/`（gitignored）。
- 實際入庫：`assets/cc0/` 約 16.3MB。
- 政策文件：`docs/reference/art_asset_policy.md` + 根目錄 `AGENTS.md`（長期規則：任何美術／特效／貼圖任務自動先搵 CC0 真實素材、記出處；新 gate `test_cc0_credits` 驗證）。

### 材質分配
| 用途 | CC0 set |
|---|---|
| Lane / tile 主題（Garden, Ember, Astral, Bone, Crystal, Royal, Fungal） | `paving_138`, `bricks_112a`, `tiles_141`, `paving_146`, `paving_070`, `paving_150`, `paving_153` |
| Centre runner（拋光深色石板，7 主題 tint） | `tiles_140` |
| Apron | `paving_070` |
| Terrace tops | `paving_138` |
| 崖壁 inner / outer / far / rubble | `rock_060` / `rock_058` / `rock_051` / `rock_030` |
| 石造道具、遺跡、柱、欄杆、CliffFacade、curb blocks | `bricks_108a` |
| 黃銅金飾 / 鐵器 | `metal_048a` / `metal_055a`（metalness map） |
| 木 | `wood_096` |
| 旗幟布料 | `fabric_061` |
| 水晶（albedo/normal/rough + emission） | `ice_003` |

## 2. 渲染 / Shader
- **`shaders/pbr_floor.gdshader`**：真實 PBR（diffuse_burley + schlick_ggx），tile-local XZ 取樣，`uv_freq = 2/9.2`（apron 4/9.2）令 9.2u scroll tile 循環無縫；albedo+normal+roughness+AO；主題 `tint`（luminance-normalised hue multiplier）+ tint_strength／brightness／saturation／contrast；runner 低 roughness（×0.40）、微金屬；解析 tangent frame 避免 GL Compatibility 缺 tangent 問題；`floor_mode` 0/1/2/4/5；`night_mix` 跟 `ArenaBuilder.set_time_of_day`。
- **`shaders/pbr_inlay.gdshader`**：FloorInlays / FixedFloorInlays 浮雕用頂點色（黃銅／琺瑯）× CC0 `metal_048a` 紋理 + roughness + 輕微 emission；`night_mix`。
- **`shaders/pbr_banner.gdshader`**：CC0 `fabric_061` 布紋 × 主題色 + 燕尾剪裁 + 金邊 + 菱形徽記 + 金屬飾邊。
- **`scripts/combat/cc0_materials.gd`**（`CC0Materials`）：材質快取；`pbr()` 建 StandardMaterial3D（albedo/normal/roughness/AO/metalness、triplanar 物體空間、vertex colour、emission、anisotropic filter）；`floor_material()`、`inlay_material()`、`banner_material()`；VFX alias 表（glow_soft→circle_05, spark→star_05, flame→flame_06, crack→scorch_02 等）。
- **`scripts/combat/arena_builder.gd`**：全部場景材質換 CC0 PBR；7 主題 × (floor/runner/apron/terrace) 材質；`set_time_of_day` 同步 `_pbr_floor_mats`／`_pbr_inlay_mats`／`_pbr_banner_mats`。
- **`scripts/combat/pixel_art.gd`**：VFX alias 解析 CC0 Kenney 貼圖（線性過濾）；additive 材質 `disable_fog = true`（Kenney sprites 為黑底 additive，否則霧會令整塊 quad 變色）；其餘程序貼圖（ring／shadow／orb 等玩法可讀性元件）保留。
- **刪除**：`shaders/anime_floor.gdshader`、`shaders/anime_inlay.gdshader`（由 PBR 版本取代）。
- 保留所有 floor node 名、plane 尺寸、FloorInlays / TerraceTops 位置、tile 佈局、三角面預算。

### VFX
- 火焰（brazier flame quads）→ CC0 `flame_06` additive、暖橙色；glow／spark／crack（死亡 decal）→ CC0 `circle_05`／`star_05`／`scorch_02` additive。
- telegraph ring（`ring`）、blob shadow、orb sprites 保持程序繪製（清晰可讀性）。

## 3. 驗證
- 新 gate **`tools/test_pbr_scene.gd` → 27/0**：PBR shader 取樣 albedo/normal/roughness/AO、scroll 42 floor surfaces + 7 inlays + 14 terrace tops 全部 pbr shader 且 mode 正確、CC0 貼圖路徑、7 套 paving set／tint、runner/apron 固定材質、fixed arena 6 個 floor nodes、`night_mix` 同步、場景 prop 材質 CC0 PBR（normal/triplanar/metal flags）、banner/crystal/flame CC0、ring 保持程序；node 名／尺寸不變。
- 新 gate **`tools/test_cc0_credits.gd` → 12/0**：manifest CC0 來源、credits 對應、磁碟上所有 `assets/cc0/` 檔案都有出處 + sha256 吻合、18 套 texture 可被 `CC0Materials.tex()` 載入、Kenney LICENSE + sprites、VFX alias 全部解析到 CC0。
- 刪除 `tools/test_anime_floor.gd`；更新 `tools/test_scale_and_boss_line.gd`（24/0）：程序貼圖清單剔除已轉 CC0 的 VFX、新增 CC0 Kenney 512px VFX alias 檢查；三角面 baselines 仍達標。
- 全套 **34 個 headless gates 全部 pass**（見 `docs/reference/gates_latest.md` 或下方清單）。
- QA：`tools/qa_scene_redesign.gd` → `docs/renders/pbr_scene/` 15 張 + 3 sheets（`sheet_pbr_overview.png`、`sheet_pbr_variants.png`、`compare_anime_vs_pbr.png`）。日／黃昏／深夜、7 主題、fixed arena、gameplay＋HUD 都已檢查；角色／波／瞄準線可讀性正常。

## 4. 已知可調
- 環境光源原本為較亮動漫風格調校；PBR albedo 較低調，地板已用 brightness 0.50–0.62 平衡，如想更光可再校 `CC0Materials.floor_material()` 的 brightness 或氣氛燈光。
- 球（orb_*）／UI 仍保留原本程序像素美術（玩法／UI 元件），未在本次「場景貼圖」範圍。
- 舊 `docs/renders/anime_floor/` 與 `anime_floor_report.md` 保留作為歷史紀錄。
