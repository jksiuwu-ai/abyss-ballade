# 3D 場景重製 + 漸進式戰鬥氣氛 / VFX（2026-12-26）

狀態：**已完成，未 commit**。範圍只包含 3D 環境（地板、崖壁平台、欄杆、道具、遺跡地標、遠景、Boss 門封、路面障礙物、粒子與天空）；玩家／敵人／波模型不變。玩法數值、相機 framing、HUD 佈局、tile pool 佈局全部保持不變。

## 1. 新程序化模型庫：`scripts/combat/arena_kit.gd`

全部原創、SurfaceTool 產生、vertex colour + 現有 pixel texture 材質（零外部資產）。內容：

- **7 套多色主題色盤 `THEMES`**（每個 tile variant 一套）：
  1. Sunken Garden（翡翠／苔綠／金／青）
  2. Ember Forge（赤陶／銅／琥珀）
  3. Astral Shrine（紫羅蘭／玫瑰／星藍）
  4. Bone Colonnade（象牙／銅綠／暗金）
  5. Crystal Grotto（青／品紅／冰藍）
  6. Royal Processional（緋紅／金／鈷藍）
  7. Fungal Terrace（青檸／梅紫／赭黃）
  每套有 stone / stone_hi / stone_dk / trim / metal / moss / wood / banner / crystal / rune / roof 等 token。
- **新幾何 primitives**：
  - `chamfered_box`（倒角方塊，44 三角面：6 內縮面＋12 邊倒角＋8 角三角）
  - `prism`（多邊形柱，可選 fluted 明暗條紋、頂底 cap）
  - `crystal` / `crystal_cluster`（6 邊雙尖晶柱、簇生）
  - `beam`、`arch_yz`（分段楔形拱石＋凸出拱心石）
  - `column`（10/12 邊凹槽柱：多層柱腳、柱身、柱頭、可斷裂）
  - `roof`（多層四坡屋頂＋飛簷角飾＋脊飾）
  - `rune_stele`（符文石碑）
  - `floor_inlays`（行車道貼地薄浮雕：邊帶、菱形紅心、馬賽克、符文虛線、板縫；全部 y≤0.04）
  - `cliff_facade`（平台向車道一面多面岩層板：4 行 irregular facets、每格微凸、倒角回牆、彩色岩層帶、符文方塊、苔蘚腳石）
  - `far_citadel`（遠景多層塔樓：八角塔身、分層屋頂、拱橋、扶壁、亮窗、光環＋晶體尖頂）
- **5 個新 Hero Landmark 家族**：
  - `hero_sun_altar`（太陽祭壇：12 邊三層圓台、4 方尖碑、16 段日輪、8 道光芒、中央水晶）
  - `hero_grand_arch`（雙凹槽柱＋10 段大拱門、拱心石、吊晶、甕、旗）
  - `hero_guardian_statue`（守衛巨像：層級台座、甲冑、肩甲、頭盔角、巨劍、圓盾、披風）
  - `hero_crystal_organ`（水晶管風琴：肋骨拱框＋5 支高低晶柱＋基座符文）
  - `hero_forge_shrine`（符文鍛爐：階梯基座、爐口、煙囪＋屋頂、兩柱、鐵砧、錘、金錠、吊晶）
  - `hero_fungal_grove`（巨型發光菌樹：扭紋菌幹、層狀菌蓋、衛星小菌、菌根、發光孢子筴）
  - 連舊 7 種（巨像／肋骨／水渠／神龕／晶洞方尖碑／獸骨／鐘樓）合共 **12 個 hero 家族**；舊 7 種改用主題色盤上色。左右 flank 用 `(variant + 0 / 6) % 12` 分配，7 個 variant 兩側全走勻 12 個家族並加入主題色 rune stele。
- 原有 `_sst_*` 舊 helpers 保留。

## 2. Scroll Arena 重砌（`scripts/combat/arena_builder.gd`）

- **地板**：每個 tile 加 `FloorInlays`（`floor_inlays` 合併 mesh，使用 `_scroll_floor_trim_mat`）：雙側主色邊帶＋金條、3 組菱形紅心石板／十字帶、符文虛線、車道板縫、角落楔形飾板；車道保持 y=0 可行走平面，全部裝飾在 |x|≤6.5、y≤0.085。
- **路緣**：每個 flank 加 `CurbBalustrade`（`_scroll_curb_kit`）：4 個倒角欄杆柱（柱帽＋水晶或 prism finial）、低扶手＋主題色飾條；全部在 x≈±6.69（車道外）。
- **崖壁**：保留 `CliffShelfInner/Far` 盒體結構但加 `CliffFacade` 多面岩層板（內壁 4 行 × 8 格、外壁 3 行 × 8 格）＋彩色岩層帶、符文嵌塊、苔石；平台上 rock columns 改用主題色（8 邊）。
- **Apron／Hero**：
  - `SideBatch_L/R` 加入主題色所有舊景物＋新 5 個 hero 家族＋2 個主題色符文石碑；頂點數每個 flank 3k–8k（原先多數 <2k）。
  - 新 hero 加 `HeroAuraGlow`、`HeroGlowLight`、crystal beds、banner、lantern。
- **Apron 道具升級**：
  - `_add_scroll_brazier`：10 邊多層火盆底座＋鐵爪＋4 層火焰＋主題色。
  - `_add_scroll_pillar`：10 邊凹槽柱（可斷裂）＋符文帶＋頂部水晶。
  - `_add_scroll_banner_post`：倒角柱腳、8 邊木柱、水晶頂飾、斜撐、主題色雙層旗＋飾帶。
  - `_add_scroll_banner`：桿頭、主題色主旗＋`BannerTabard` 疊層＋兩個流蘇。
- **Far / 背景**：
  - `_build_scroll_far_layer` 改用 `far_citadel`（多層塔、拱橋、窗、光環、晶頂）＋2.4 尺吋 glow beacon；仍 7 clusters。
  - `_build_scroll_background` 7 個 `BgRidge` 改用每 tile 主題色＋8 邊。
- **Gate seal**：`GateSealKit` 合併 mesh（5.55 處 10 邊凹槽柱、柱頂水晶、rune steles、扶壁、跨欄＋金線、5 粒懸掛晶體、三層台階），保留 `ScrollBossSeal` root／`SealBarrier`／`SealGlyph`、alpha 控制 visible。
- **VFX 粒子**：新增 `ScrollFireflies`（44）、`ScrollPetals`（38），連固定場地既 `FixedFireflies`／`FixedPetals` 同現有 motes；由 `set_time_of_day()` 調色：日間淡金微塵 → 黃昏琥珀 → 夜晚青藍螢火；花瓣由暖金→粉→灰紫。
- **固定場地 FixedArena**：`_build_fixed_rich_details()` 加 `FixedFloorInlays`（floor_inlays 主題 5）、`FixedCurbBalustrade`（±6.69 高低柱／水晶）、`FixedPropKit`（水晶叢＋符文石碑）、固定螢火／花瓣；舊固定材質由藍紫調成暖砂岩／象牙／緋紅金，保留原有地標與玩法結構。
- **路面障礙物（`scroll_obstacle.gd`）**：加 `ObstacleKit` 合併 mesh（倒角基座、9 邊主石、8 邊頂石、金帶、6 邊晶冠×3）＋原 iron bindings／rune／核心晶體；collision／radius／shadow／node 名不變。
- **Lane 安全**：`test_scroll_sides.gd` 要求所有 side decor |x|≥6.6、SideBatch ≥7.15；banner post 外移至 x=±7.52，所有 kit 幾何維持在 apron 7.3..7.8／platform 7.8+，車道中央保持清晰。

## 3. 漸進式氣氛：`scripts/combat/run_atmosphere.gd` ＋ `shaders/run_sky.gdshader` ＋ `shaders/vignette.gdshader`

### 時間曲線
- `depth ∈ [0,1]`；`time_progress = clamp((combat.elapsed - 3) / 480, 0, 1)`，`smoothstep`，再加 **segment 獎勵**：`+0.035 × segment_index`、`boss_warning` +0.05、`final_boss` +0.05（＋pressure）；即係約 **8 分鐘**主下降、3 段完整 run（~9 分鐘）到最深，Boss 戰／後段再深少少。
- `combat.elapsed` 只喺 playing 累加；draft／pause 凍結；`enter_character_select()`／`start_run()` reset 到 bright dawn；`victory`／`game_over` hold 當前 depth 唔 snap。
- `update_atmosphere(delta)` 每 frame 用 `1 - exp(-1.7 δ)` 平滑追 target；`debug_apply_time(sec)`／`set_debug_darkness(d)`／`get_darkness()` 供測試同 QA。

### 6 段 Keyframe（全部喺 `RunAtmosphere.STOPS`）
| 階段 (t) | 太陽 energy／色 | Ambient | 天空 | Fog | Glow | 曝光／亮度／飽和 | 太陽方位 y |
|---|---|---|---|---|---|---|---|
| Dawn 0 | 1.42 暖白 | .72 | 天藍→桃金、雲 | .0022 暖霧 | .32 | 1.0／1.0／1.15 | -36° |
| Golden 0.22 | 1.20 金 | .58 | 青→橙金 | .0031 | .42 | .99／.98／1.14 | -14° |
| Dusk 0.45 | .90 橙紅 | .42 | 紫→玫瑰橙 | .0042 紫粉 | .55 | .96／.95／1.10 | +8° |
| Blue hour 0.68 | .62 冷藍紫 | .30 | 深紫藍、星現 | .0058 | .68 | .93／.92／1.06 | +22° |
| Twilight 0.86 | .45 藍 | .24 | 近黑＋星／星雲 | .0074 | .82 | .91／.89／1.04 | +30° |
| Abyss 1.0 | .40 冷藍 | .24 | 深藍黑＋星河／極光 | .0088 | .95 | .90／.88／1.02 | +36° |

- **唔止係變暗**：色相由暖金→玫瑰→紫→藍黑一路轉，太陽由左上前方降到右後低角（影子拉長轉向），fog 加濃轉色，glow／bloom／星光／星雲／極光逐級加強，世界燈由「日照主導」變成「火盆／水晶／月光／螢火主導」。
- 夜間保留可讀性下限（end sun .40、ambient .24、exposure .90），配合大量 emissive 水晶、火盆、火盆燈／英雄燈、玩家及波光、敵人底座 rim；QA 圖 `16_gameplay_readability_abyss.png` 證明日／暮／夜都睇得清波、敵人、底座、瞄準線。

### 天空 shader（`shaders/run_sky.gdshader`, `shader_type sky`）
- 天頂／地平線／地面 3 段漸層＋地平線霞光
- 太陽／月亮圓盤＋雙層光暈（用 DirectionalLight 方向）
- fbm 漂移雲帶（日間為主，入夜淡出）
- 星點（hash cell，閃爍）＋星塵
- 星雲帶＋垂直極光絲（紫／青／品紅），late-run 先出現
- uniform：`depth`、`drift`、各色 token、`star_amount`、`nebula_amount`、`aurora_amount`、`cloud_amount`、`sky_brightness`、`sun_dir`。

### Arena ↔ 氣氛
- `ArenaBuilder.set_time_of_day(d)`：
  - `_flicker_lights` 火盆／固定水晶燈／gate light：`base × (0.82 + 0.36d)`；scroll 動態燈（`_dynamic_lights`）：`base × (1 + gain(d − 0.25))`，入夜更亮成為暖／冷光池。
  - `_pulse_mats` 符文／水晶 emissive：`(base + amp sin) × (0.88 + 0.34d)`。
  - 螢火／花瓣粒子顏色同速度跟 d 變；`_scroll_dust_nodes` 夜間混入冷藍。
- HUD `Vignette` shader 新增 `depth` uniform：四角略收緊＋由深藍轉深紫黑；唔影響任何 UI rect。
- 事件反應：Boss warning 令 target +0.05（天色即時沉少少）、最後 Boss pressure +0.05、後段 segment bonus，全部只加深唔會反白。

### 連線
- `combat_scene.gd`：`const RunAtmosphereScript`、`var atmosphere`；`_ready` 喺 `hud.bind` 後建立 `RunAtmosphere` 並 `setup(self, arena, camera, hud)`；`_process` 頂部 `atmosphere.update_atmosphere(delta)`；`start_run()`／`enter_character_select()` reset；`enter_character_select` 前 reset 令 menu 保持破曉。
- 相機、波、敵人、UI 邏輯零改動。

## 4. 測試 / QA

### 新 gate：`tools/test_scene_atmosphere.gd` → **40 pass / 0 fail**
- Kit：chamfered box 44 tris、10 邊 prism 頂點數、crystal cluster、6 個新 hero 合共 >6000 頂點、無 NaN、7 個主題 banner／crystal 色盤全唔同。
- Scroll：7 tiles／左右 pivots 7+7／far 7+7／bg 7／FloorWing 保留；每 tile 有 `FloorInlays`、每 flank 有 `CliffFacade`、`CurbBalustrade`、`SideBatch_L/R`；冇 RunnerTrim／DirChevron／FogCurtain，ScrollEnergyWall 0 子節；`SideBatch` 頂點 >40k（實測約 6.2 萬）；新 hero 燈 ≥4（實測 5）；7 套 banner／crystal 材質；inlay 平貼車道；side batch 唔入 lane、高度 ≤7.0。
- Fixed：`FixedFloorInlays`／`FixedCurbBalustrade`／`FixedPropKit` 存在；atmo 有 fireflies／petals；`_dynamic_lights` ≥6；`GateSealKit` 存在。
- 氣氛：dawn sun 1.42 / amb 0.72 / fog 0.0022（<0.0045 telephoto 預算）、background=BG_SKY、star≈0；6 個時間取樣 sun／ambient／exposure 單調下降、fog／glow／star 單調上升；end sun<45% 起始、fog>3×、star>0.9；夜間可讀性下限（sun≥.38、amb≥.22、exp≥.89）；saturation 下降＋sun azimuth 掃 >40°；HUD vignette depth 同 sky depth／nebula 跟隨；arena 燈夜間更亮、螢火轉青藍、花瓣轉色；boss warning／late segment 額外加 depth；victory hold；reset_run／character_select／start_run 回破曉。

### 全套 Gates（headless）全部 pass
test_scene_atmosphere 40/0、test_scroll_mode 306/0、test_scroll_sides 16/0、test_scroll_inworld_expansion 28/0、test_telephoto_camera 12/0、test_arena_bounds 30/0、test_phase1–5 46/166/137/130/219、test_stage_director 130/0、test_enemy_base_polygon 32/0、test_enemy_poly_visual 65/0、test_player_visual_scale 24/0、test_player_rig25d 58/0、test_cutout_2d 323/0、test_vesper3d 243/0、test_vesper_facing 114/0、test_rig25d 92/0、test_rigby25d 103/0、test_web25d 53/0、test_web_joystick 82/0、test_combat_hud_layout 46/0、test_enemy_no_knockback 22/0、test_speed_controls 60/0、test_ui_skin 14/0、test_ui_polish 16/0、test_ui_pointer_controls 15/0、test_expansion_slow_motion 25/0、test_draft_ui 26/0。

### QA renders（`docs/renders/scene_redesign/`）
- `sheet_overview.png`：dawn overview／dusk／abyss gameplay＋HUD／fixed arena。
- `sheet_scroll_variants_dawn.png`：7 個 scroll variant（破曉）＋ fixed arena。
- `sheet_timeline_dawn_to_abyss.png`：t=0／100／220／320／430／540s 六段時間軸。
- 逐張：`01_dawn_scroll_overview.png`、`02–07` variant 1–6、`09_dawn_fixed_arena.png`、`10–15` timeline、`16_gameplay_readability_abyss.png`。
- 重現：
  ```powershell
  godot --path . --resolution 1280x720 --script res://tools/qa_scene_redesign.gd -- docs/renders/scene_redesign
  ```

## 5. 已知限制 / 可再調
- 破曉整體偏明亮柔和（暖桃／薰衣草色調），如果更想要高飽和日光可以再調高 `saturation` 同主題 mid-tone 對比。
- 新 hero 模型係合併喺 `SideBatch` 既 vertex-colour mesh，唔可以逐個 node 獨立動；現有 `SideBannerPivot`／`SideLanternPivot`／glow／粒子仍獨立動。
- 未量測 desktop／web frame time 對比；新增幾何集中喺 14 個合併 SideBatch＋7 個 inlay＋14 個 facade/curb mesh，tile 數同 Light 數冇增加。
- 固定場地維持原有 diorama 輪廓，只加 kit 裝飾同換色；主要 visual 投資喺預設 scroll mode。
