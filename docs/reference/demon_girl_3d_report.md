# Demon Girl（VESPER）真 3D 重建報告 — Phase 0–6 第一版完成

日期：2026-12-25  
狀態：**新真 3D VESPER 已接入 Godot 並成為 VESPER 預設視覺；F6 即時切換「新 3D ↔ 2D v2 cutout」；舊 procedural 3D 保留作 code fallback。未 commit / push / deploy。**  
前序文件：Phase 0 授權審核 `docs/reference/demon_girl_3d_license_audit.md`、Phase 1 規格 `docs/reference/demon_girl_3d_spec.md`、2D v2 報告 `docs/reference/demon_girl_2d_report.md`。

---

## 0. 一頁摘要

| 項目 | 結果 |
| --- | --- |
| 路線 | 純 Blender 原創程序化建模 → 自寫骨架／權重／動畫 → GLB → Godot 真 3D cel + outline shader（商業安全；唔使用 AI 3D 生成 mesh） |
| 參考 | 用戶兩張 Nano Banana 3 六格 turnaround sheet（REF-A 2D v2 用、REF-B 今次新上傳嘅 3D 補充參考）；全部只作視覺設計依據，唔入 build |
| 部件 | 10 個獨立 mesh 部件：Head／Hair／Horns／Body／Dress／Sleeves／Legs／Boots／Wings／Staff（法杖爪、orb、寶石、蝴蝶結、十字架、鏈、扣帶、綁帶全部獨立幾何） |
| 骨架 | 43 骨（核心＋手臂／腿／頭髮 7 條／翼 4 段／裙 6 方向＋2 垂片／蝴蝶結帶×2／staff→orb），每 vertex ≤4 weights |
| 動畫 | `idle` 2.4s loop、`run` 0.667s loop（4-phase 跑動）、`cast` 0.9s one-shot（舉杖、orb 放大）、`hit` 0.5s one-shot；頭髮／翼／裙／蝴蝶結有次級擺動 |
| HD LOD | **91,206 tris / 48,262 verts / 17 surfaces / 11 materials / GLB 3,272,404 bytes（約 3.27 MB）** |
| Web LOD | **27,163 tris / 15,589 verts / 同一 43 骨骨架＋4 clips / GLB 1,187,936 bytes（約 1.19 MB）**（Decimate collapse 後仍保留 vertex colours＋weights） |
| 上色 | 全部原創 vertex-colour 多層漸層（逐束髮片 grooves／高光塊／紫粉內層、角根→尖漸層、翼膜徑向通透、眼虹膜多段色、orb 玻璃漸層、布料摺皺亮暗）＋ 11 種材質 cel shader（3 段 toon、rim、toon specular、emissive、色相保留 highlight roll-off、頭髮 angel-ring sheen） |
| 頭髮（2026-12-25 第二輪） | **逐束髮片＋髮絲細節**：77 條獨立 lens-section 髮片／髮絲（13 底層後髮片＋10 overlay 片＋7 紫粉內層束＋左右側髮各 5 片＋13 瀏海片＋5 瀏海微束＋15 條 split-tip 分叉＋8 條 flyaway 細絲）；每片外側有 3 條脊線／2 條溝槽、尖薄邊、內側微凹，逐片扭轉；髮片色帶 grooves 墨線、脊線高光、分叉／細絲 tips |
| Godot | `scripts/combat/vesper3d/vesper3d_model.gd`、`shaders/vesper3d_cel.gdshader`、`shaders/vesper3d_outline.gdshader`；`player.gd` 預設新 3D、F6 ↔ 2D v2；orb 有專屬 OmniLight3D＋additive billboard glow |
| 效能 | 1280×720、180 frames 實測：3D HD **3.28 ms**（305.1 FPS）、3D Web **3.23 ms**（309.6 FPS）、2D v2 **3.50 ms**（286.1 FPS） |
| Web build | `--export-release "Web"` 成功（`index.pck` 38.0 MB，已確認含 `vesper3d_web`、`vesper3d_hd`、`vesper3d_cel`、`hair_sheen`）；runtime 依 `OS.has_feature("web")` 自動揀 Web LOD |
| Gates | `test_vesper3d` **243/0**、`test_cutout_2d` **323/0**、`test_vesper_facing` 114/0、HUD 46/0、web joystick 82/0、phase1–5 46/166/137/130/219、arena 30/0、input/melee OK、playtest OK |
| QA | 34 張 rendered QA＋6 張總表（`docs/renders/demon_girl/vesper3d/`）＋qa_meta.json；Blender 回合圖（`docs/renders/demon_girl/phase_3d/hd`、`web`） |

---

## 1. 你提出嘅要求 → 對應成果

| 要求 | 實作 |
| --- | --- |
| 真 3D（真 skinned mesh、真陰影／真轉向，唔係 billboard） | 10 個 `MeshInstance3D` 全部 skinning 落 43 骨 `Skeleton3D`；真 3D 深度、cast shadow on；Player `_facing_root` yaw 令模型真正面向 aim 方向（±72° 內平滑轉向） |
| 最高解像度／最精細、免費 | 本地原創程序生成（免費）；HD 91k tris／Web 27k tris；部件／配件／髮片獨立幾何（77 條髮片／髮絲）；4K 實拍宣傳 render 可隨時由 Blender 場景加大解像度輸出（`preview.py` 改 res 即可） |
| 上色最豐富仔細 | 11 材質 + 48k 頂點逐點 authored 漸層：逐束髮片 grooves／高光塊／紫粉內層髮尾、角漸層＋高光條、眼虹膜 5 段色＋多個高光、翼膜 徑向 4 段＋rib 陰影＋亮邊、orb 玻璃高光＋洋紅 rim、布料 fold shading、皮革／金屬高光等；cel shader 再加 rim／spec／emissive／頭髮 angel-ring sheen |
| 動作最流暢 | 30fps clips、AnimationPlayer 0.14s crossfade、run 4-phase 步態（contact/passing×2）、頭髮／翼／裙／蝴蝶結 滯後擺動、orb 骨脈動；cast/hit one-shot override 自動返回 base；run 速度跟 `auto_run_ratio` 微調 |
| 1）同時出 Web build | 同一骨架／動畫的 Web LOD GLB（27,163 tris）；`Vesper3DModel` 在 Web 自動載入 `vesper3d_web.glb`；Web export 成功並確認 PCK 包含 Web GLB／cel shader／hair sheen |
| 2）F6：新 3D ↔ 2D v2 | 預設 `cutout_2d_enabled=false` = 新 3D；F6 即時切到 2D v2 cutout（SubViewport billboard）、再按返 3D；舊 procedural 3D 只作 fallback（parked at y=-1000） |
| 3）AI 授權唔合格即純 Blender | Phase 0 審核後直接採純 Blender 路線；Hunyuan3D 2.0 Community License 有地域（歐盟／英國／南韓）＋100 萬 MAU＋分發條款，本地亦只有 DiT 權重；TRELLIS 2 未安裝權重 → 全部唔用於最終資產 |
| 4）獨立建模／拆件 | 每個部件獨立 mesh；法杖（爪×4 組、orb、寶石、ring nodes）、蝴蝶結×4（loop＋knot＋swallow-tail 飄帶）、十字架吊飾×2（鏈節＋十字＋端球）、靴扣帶／金屬扣、束腰綁帶、荷葉邊裙 ×4 層、不對稱垂片 ×2、翼（膜＋臂骨＋指骨＋爪）、角×2、髮片／髮絲 77 條全部獨立生成 |

---

## 2. 參考圖與設計依據

- **REF-A**：`docs/reference/demon_girl_turnaround_sheet.png`（第一張 2000×2000 六格；2D v2 runtime 所用）。
- **REF-B（今次新上傳）**：`docs/reference/demon_girl_turnaround_3d_ref.png` / `.jpg`（由用戶 2026-12-24 上傳的 `Character_back_view_illustration_93bdb215.png` 解碼保存）；切格在 `assets/characters/demon_girl/turnaround_3d_ref/`，`reference.json` 記錄來源與用途。與 REF-A 同一角色設計；正面與背面最乾淨，用作 3D 建模／上色對照。
- 兩張圖**只作設計參考**，冇被複製入 GLB／build；`docs/renders/demon_girl/vesper3d/reference/` 有 contact sheet。
- 設計一致性：2.5 頭身 Q 版、黑長髮＋灰紫高光帶＋紫粉內層髮尾、紫角、蝙蝠翼、露肩深灰紫洋裝（前後束腰交叉綁帶、領結＋前腰後腰蝴蝶結、鐘形袖、兩層荷葉邊裙＋左右長垂片、裙側十字架）、大腿襪（絕對領域）、厚底扣帶短靴、右手（+X；正面畫面左）持黑爪洋紅光球法杖＋粉紅寶石。

---

## 3. 商業授權摘要（詳見 `demon_girl_3d_license_audit.md`）

- **最終 3D 成品**：全部由 `tools/blender/vesper3d/` 原創程序生成（mesh、vertex colours、UV 無外部貼圖、骨架、權重、動畫），由 Blender 5.3.1 匯出 GLB。Blender 為 GPL 工具，其輸出不受 GPL 約束；glTF exporter 為 Blender 內建。
- **未採用**：Tencent Hunyuan3D 2.0（Community License 地域／規模／分發限制；本地僅有 DiT fp16 權重）、TRELLIS／TRELLIS 2（本地無權重）、Tripo／Meshy 等網上 API 節點（收費／條款）。
- **Runtime**：Godot 4.8（MIT）＋本專案原創 GDScript／GDShader；無外部 HDRI／字體／材質／動作庫。
- **參考圖**：Nano Banana 3 生成、用戶提供；平台條款由用戶自行確認；只作設計參考。
- 以上非法律意見，商業發佈前請自行覆核。

---

## 4. 生成 Pipeline

```
tools/blender/vesper3d/
  config.py       調色板、尺寸、質素設定（hd / web）
  core.py         MeshAcc、顏色工具、tube / ellipsoid / loft / grid patch / box、材質、build_object
  parts_head.py   頭（ellipsoid）、動漫臉 decals（眼白／虹膜 5 段漸層／瞳孔／高光×4／上眼線＋眼尾／下眼線／眉／腮紅＋斜線／鼻／微笑嘴／下巴陰影）、頭髮（`add_hair_blade` 逐束髮片：cap＋13 底層後髮片＋10 overlay 髮片＋7 內層紫粉束＋左右側髮各 5 片＋13 瀏海片＋5 瀏海微束＋4 split-tip 分叉×3 組＋8 條 flyaway 細絲）、角×2（含底座圈）
  parts_body.py   頸、身軀皮膚、肩、手臂×2、左手（5 指）、右手握杖（4 指＋拇指）、腿＋大腿襪（襪口滾邊、絕對領域）、厚底短靴（slouch 靴筒、翻折靴口、鞋頭、厚底、鞋跟、2 條腳踝帶＋扣、靴口扣、腳背帶）
  parts_dress.py  上身（bust 起伏、甜心領、荷葉邊 top piping）、前／後束腰面板＋邊帶＋交叉綁帶、腰封、4 層裙（主裙＋2 層 ruffles）、不對稱垂片×2＋滾邊、十字架吊飾×2、蝴蝶結×4（前腰／後腰／前頸／後頸，含 loop、knot、swallow-tail 飄帶）、choker＋小寶石、泡泡袖×2＋鐘形袖×2（內裡 shell＋袖口滾邊）
  parts_props.py  蝙蝠翼×2（扇形膜 billow＋scallop 邊＋臂骨＋4 指骨＋爪）、法杖（杖身、矛尖、6 個竹節環、杖頭座、大彎爪＋外倒刺＋小爪＋4 支托爪、球體 orb、寶石＋2 支寶石爪）
  rig.py          43 骨 armature、bind_meshes（vertex group 驗證）、pose→local quaternion 工具、4 個 actions、GLB export
  preview.py      EEVEE studio（soft ground＋4 sun lights）＋ orthographic views / closeups
  build.py        CLI：build → stats → render → export GLB → save .blend
```

重建指令（repo root）：

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup `
  --python tools\blender\vesper3d\build.py -- --quality both --export --render --anim
```

輸出：
- `assets/characters/demon_girl/vesper3d/vesper3d_hd.glb`（3.27 MB）
- `assets/characters/demon_girl/vesper3d/vesper3d_web.glb`（1.19 MB）
- `assets/characters/demon_girl/vesper3d/build_stats.json`
- `build/blender_vesper3d/vesper3d_{hd,web}.blend`
- `docs/renders/demon_girl/phase_3d/hd/`（12 張 turnaround／closeups＋`anim/` 17 張動畫 frame）、`phase_3d/web/`（front／three_quarter／left／back）

---

## 5. 部件、材質、骨架與動畫

### 5.1 部件 tris 分佈

| 部件 | HD verts | HD tris | Web verts | Web tris | 內容 |
| --- | ---: | ---: | ---: | ---: | --- |
| Head | 2,167 | 3,512 | 1,734 | 2,738 | 頭形球體＋整個臉部貼面 decals（M_Eye） |
| Hair | 15,842 | 30,856 | 4,546 | 8,331 | hair cap＋77 條髮片／髮絲：底層後髮 13 片（4 條 split-tip）、內層紫粉 7 束、overlay 10 片（5 條 split-tip）、側髮每側 5 片＋2 後 flyaway、瀏海 13 片（4 條 split-tip）、瀏海微束 5 條 |
| Horns | 764 | 1,512 | 278 | 540 | 彎角×2＋底座圈 |
| Body | 2,588 | 4,832 | 1,168 | 2,056 | 頸、軀幹皮膚、肩、手臂×2、肘、手×2 |
| Dress | 13,254 | 24,536 | 3,312 | 5,439 | 上身、面板、綁帶、腰封、裙×4 層、垂片×2、十字架＋鏈×2、蝴蝶結×4、choker |
| Sleeves | 2,518 | 4,800 | 613 | 1,079 | 泡泡袖×2、鐘形袖外殼＋內裡＋袖口 rim |
| Legs | 1,616 | 3,112 | 646 | 1,200 | 腿×2、襪口滾邊、膝蓋軟體 |
| Boots | 3,924 | 7,516 | 1,118 | 2,010 | 靴筒×2、靴口、鞋身、鞋頭、厚底、鞋跟、帶×3、扣×3 |
| Wings | 2,436 | 4,512 | 1,226 | 2,112 | 翼膜×2、臂骨、腕、爪、指骨×4、指尖 |
| Staff | 3,153 | 6,018 | 948 | 1,658 | 杖身、矛尖、環、杖頭座、爪、orb、寶石、寶石爪 |
| **合計** | **48,262** | **91,206** | **15,589** | **27,163** | 10 個 mesh objects、17 surfaces |

（註：`build_stats.json` 嘅 vertex 數係 Blender 頂點數；GLB runtime 因法線／材質邊界拆點後 HD 為 48,302、Web 為 15,611。Web LOD 由 HD collapse-decimate：Hair ratio 0.27、Dress 0.31、其餘 0.36–0.78。）

### 5.2 材質（11）

`M_Skin`、`M_Hair`、`M_Horn`、`M_Dress`、`M_Ribbon`、`M_Leather`、`M_Metal`、`M_Wing`、`M_Eye`、`M_Orb`、`M_Gem`。
所有材質 Blender 端以 vertex colour → Principled Base Color；`M_Orb`／`M_Gem` 另帶 emission。匯出 GLB 時全部 17 個 primitive 都帶 `COLOR_0`（glTF 用 normalized ushort RGBA），Godot 端全面替換成 cel ShaderMaterial。

### 5.3 骨架（43 骨）

- 核心：`root → hips → spine → chest → neck → head`
- 手臂：`chest → upper_arm_L/R → forearm_L/R → hand_L/R`；`hand_R → staff → orb`
- 腿：`hips → thigh_L/R → shin_L/R → foot_L/R → toe_L/R`
- 頭髮（parent `head`）：`hair_back_C`、`hair_back_L/R`、`hair_side_L/R`、`hair_bang_L/R`
- 翼（parent `chest`）：`wing_L → wing_L_tip`、`wing_R → wing_R_tip`
- 裙（parent `hips`）：`skirt_s_R`、`skirt_f_R`、`skirt_f_L`、`skirt_s_L`、`skirt_b_L`、`skirt_b_R`、`drape_L/R`
- 蝴蝶結帶：`ribbon_front`（spine）、`ribbon_back`（hips）

### 5.4 頭髮 v2：逐束髮片＋髮絲細節（2026-12-25 第二輪）

- **由圓管 lock 改為 lens-section 髮片**（`add_hair_blade`）：每片有凸起外表面（3 條脊線／2 條溝槽，`grooves=2`、谷深 0.34）、尖薄邊、微凹內表面；沿路徑逐片扭轉（±3–9°）、根部埋入頭蓋、尖端收成一點；`outer` 決定脊線面向（後髮 −Y、瀏海 +Y、側髮沿徑向 hint）。
- **層次**：底層後髮 13 片（長至 z≈1.42–1.62、深色）→ 紫粉內層 7 束（較短、紫粉漸層，穿出底層髮尾）→ overlay 10 片（短至 z≈1.66–1.88、較亮、帶 base_lift）→ 左右側髮各 5 片（wrap 主板 + 前薄片 + 臉頰片 + 後側翹片 + 耳前細 flyaway）＋每側 2 條後 flyaway；瀏海 13 片由頭頂分線長出、貼住頭蓋，ftip 在眉上 z≈2.83–2.88，另加 5 條瀏海微束。
- **Split-tip 分叉**：15 條次級髮絲由主髮片 68–78% 位置分叉而出（後底層 4、overlay 5、側髮 2、瀏海 4），令髮尾有自然分岔層次。
- **色帶**：`_blade_color_fn` 以 `s`（葉寬 −1..1）、`face`（外／內面）、`ridge`（谷→脊）計算：外表面脊線提亮、溝槽加墨、高頻縱向髮絲紋（sin(s·19)）、邊緣壓暗、中段 sheen 帶、頭頂 blobs 高光帶（沿脊線加強）、下段內側紫漸層＋粉紅 tips；髮帽加細密髮絲條紋。
- **Cel shader（頭髮）**：`vesper3d_cel.gdshader` 新增 `hair_sheen`（M_Hair=0.30）— 以 half-vector（view＋上方向）形成會隨視角／轉向移動的 angel-ring 高光帶，並用 normal 正弦打散成髮絲狀（`ring * streak * strand_flow`），在 Godot 實機令頭髮轉向時有流動高光。
- **配套**：髮片權重仍然只對應現有 `hair_back_C/L/R`、`hair_side_L/R`、`hair_bang_L/R` 骨（無新增骨）；Web LOD 以 Hair ratio 0.27 decimate，仍保留 4 束主髮片層次與高光帶。

### 5.5 動畫（30 fps，glTF actions）

| Clip | 長度 | 循環 | 重點 |
| --- | --- | --- | --- |
| `idle` | 72 f / 2.4 s | 線性 | hips 呼吸起落、脊椎／胸／頭微動、左臂微擺、翼慢開合＋tip 滯後、髮束／裙／垂片／飄帶微擺、orb 骨 scale 1.00–1.075 |
| `run` | 20 f / 0.667 s | 線性 | 4-phase 跑步：f0 左腿前 contact、f5 passing（右膝折起）、f10 右腿前 contact、f15 passing；thigh ±34°、shin 屈膝至 -62°、foot/toe 蹬地；hips 上下 +0.03/−0.02、前傾 -7°、Z twist ±7°；胸反 twist、左臂大幅擺、右臂持杖微擺＋staff 反向穩定；翼後掠、髮裙向後飄、ribbon 後飛；orb pulse 1.05–1.10 |
| `cast` | 27 f / 0.9 s | 一次 | f4 微後仰蓄力 → f11 右臂前舉、staff 前推、上身／頭前傾、翼張開 20°、髮裙後飄、orb scale 1.46 → f17 餘勢 → f27 回 neutral；Godot 端 orb 光同時增強＋光暈放大 |
| `hit` | 15 f / 0.5 s | 一次 | f2 峰值：hips 下沉、脊椎／胸後仰、頭後仰＋側擺、左臂外張、翼彈開、髮前甩、裙彈起、orb 縮到 0.86 並變暗；f5 回彈、f15 neutral |

---

## 6. Godot 接入

### 6.1 新檔案

- `scripts/combat/vesper3d/vesper3d_model.gd`
  - `_ready()`：`OS.has_feature("web")` → `vesper3d_web.glb`，Desktop → `vesper3d_hd.glb`（`force_lod` 可測試 override）。
  - 實例化 GLB → 找 `Skeleton3D`／`AnimationPlayer`／全部 `MeshInstance3D`；逐 surface 用原 glTF 材質名對應 11 個 runtime cel ShaderMaterial（`set_surface_override_material`）；材質共享；`next_pass` 掛 outline（眼／orb／寶石唔加 outline）。
  - 設定 idle／run loop、cast／hit 一次；`_process` 管理 override timer、orb 光脈動、glow 跟 orb 骨世界座標。
  - `set_motion(moving, speed_ratio)`：移動→`run`（speed_scale 0.86–1.34），停→`idle`；`play_cast()` / `play_hit()` / `reset_state()` / `set_active()`。
  - `orb` 位置由 `Skeleton3D.get_bone_global_pose()` 取得；`OmniLight3D`（magenta，energy ~0.9）＋ billboard additive QuadMesh glow（0.96 world，radial GradientTexture2D）。
  - 診斷 API：`model_ready`、`model_path`、`tri_count`、`vertex_count`、`surface_count`、`material_names`、`get_clip_names()`、`get_active_anim()`、`get_override_anim()`、`get_skeleton()`、`get_orb_light()`、`get_orb_world_position()` 等。
- `shaders/vesper3d_cel.gdshader`（`unshaded, cull_disabled`，Forward+／Compatibility 通用）
  - 全部用 **view-space 固定三燈**（key 左上偏前、fill 右下、rim 背後）→ 任何鏡頭角度／角色面向都有穩定動漫光感；3 段 banding（暗部→亮部→highlight step）、shadow tint、fill、rim（per-material 色）、toon specular（thresholded Blinn）、`hair_sheen` angel-ring 髮絲高光帶（M_Hair）。
  - Godot 會將 glTF `COLOR_0` 再 linearise 一次，shader 先用 `linear_to_srgb3(COLOR)` 還原作者 linear 色。
  - 反飽和處理：emission（orb 1.05、gem 0.86、metal 0.10、eye 0.05、horn 0.08）＋ rim 自發光；最後 per-material `brightness` ＋ **色相保留** highlight roll-off（以 max channel 按比例壓縮，唔會再出現粉紅→綠色偏移或過曝死白）。
- `shaders/vesper3d_outline.gdshader`：`cull_front` inverted hull，`outline_width 0.0065`（model space），深紫 #160d22；`next_pass`。
- `tools/test_vesper3d.gd`：243 checks headless gate（見 §8）。
- `tools/qa_vesper3d.gd`：34 張 rendered QA＋perf（見 §7）。

### 6.2 Player 修改（`scripts/combat/player.gd`）

- 新增 `const Vesper3DModel = preload(...)`、`VESPER3D_SCALE := 1.032`、`_vesper3d`、`_vesper3d_group`（掛在 `_pivot` 下，scale 1.032 → 總高與 2D v2 `CUTOUT_WORLD_HEIGHT 3.90` 一致）。
- `cutout_2d_enabled` 預設由 `true` 改為 **`false`**（false = 新真 3D；true = 2D v2）。
- `_apply_cutout_visibility()` 重寫：
  - `show_cutout = is_vesper and cutout_2d_enabled and alive`
  - `show_new3d = is_vesper and not cutout_2d_enabled and alive and model_ready`
  - `show_old3d = is_vesper and not cutout_2d_enabled and alive and not model_ready`（fallback）
  - `_cutout_sprite/_cutout_shadow/_cutout_viewport`、`_vesper3d.set_active`、`_vesper3d_group.visible`、`_vesper_group.position.y = 0 or -1000`、legacy `_staff_light/_lantern_light.visible` 全部依上述 flags。
- `_update_vesper3d_visual()`：每 frame 以 `combat.state == "playing"`、`moving_amount > 0.06 or auto_run_ratio > 0.1` 驅動 `set_motion()`；aim 唔會 trigger run。
- `apply_damage()` → `_vesper3d.play_hit()`；`cast_nova()` → `_vesper3d.play_cast()`；`reset_for_run()` → `reset_state()`；`play_death()` → 經 `_apply_cutout_visibility()` 隱藏 model＋orb 光；`_apply_model()` switch 角色時 reset；`toggle_cutout_mode()` 切換後 reset 兩邊 rig。
- `get_vesper3d_model()`、`get_vesper3d_group()` getters。
- `scripts/combat/combat_scene.gd`：F6 toast 文字「3D 備份模式」→「3D 高精度模式」（「2D 拆骨模式」不變）。
- 其他 gameplay：移動、碰撞、射速、球速、aim clamp ±72°、NOVA 數值、F1–F5/F7–F9、Rapidist／Piercer legacy 模型全部不變。
- 備註：`hud.gd` 在本次工作期間有並行 WIP 改動（`const Skin`→`const UiSkin`）；我哋冇保留任何 hud.gd 改動，最终 gate 以當時工作區版本為準（全部通過）。

---

## 7. QA 截圖、Web export 與效能

### 7.1 檔案位置

- **Godot 實機 rendered QA**：`docs/renders/demon_girl/vesper3d/`
  - 34 張 1280×720 PNG：
    - 戰鬥中：`01_gameplay_3d_aim_up_idle`、`02_gameplay_3d_aim_left40`、`03_gameplay_3d_aim_right40`、`04_gameplay_3d_aim_left_max`、`05_gameplay_3d_aim_right_max`、`06/07_gameplay_3d_run_a/b`、`08_gameplay_3d_cast`、`09_gameplay_3d_hit`
    - F6（gameplay 鏡頭＋HUD）：`10_gameplay_3d_default`、`11_gameplay_2d_v2_after_f6`、`12_gameplay_3d_restored`、`43_gameplay_weblod`
    - 近鏡（studio backdrop）：`20_closeup_3d_front`、`21_closeup_3d_front_three_quarter`、`22_closeup_3d_face`、`23_closeup_3d_back`、`24_closeup_3d_back_three_quarter`、`25_closeup_3d_lower_front`、`26_closeup_3d_lower_back`、`27_closeup_3d_staff_head`
    - 動作：`30_closeup_3d_run_0..3`、`31_closeup_3d_cast_windup`、`32_closeup_3d_cast_release`、`33_closeup_3d_hit_peak`
    - Web LOD：`40_weblod_front`、`41_weblod_back`、`42_weblod_run`
    - F6 近鏡 A/B：`50_ab_closeup_3d_front`、`51_ab_closeup_2d_v2_front`、`52_ab_closeup_3d_restored`
  - 6 張總表：`sheet_01_gameplay_3d.png`、`sheet_02_f6_gameplay.png`、`sheet_03_closeups.png`、`sheet_04_run_cast_hit.png`、`sheet_05_web_lod.png`、`sheet_06_f6_closeup_ab.png`
  - `qa_meta.json`（captured/ perf / rig_report / web_report）、`reference/`（REF-B sheet＋contact sheet）
- **Blender 回合圖**：`docs/renders/demon_girl/phase_3d/hd/`（front/back/left/right/three_quarter/three_quarter_staff/back_three_quarter、face/upper_back/lower_front/lower_back/staff_head、`anim/` 17 張）、`phase_3d/web/`（front/three_quarter/left/back）
- **2D v2 舊 QA** 仍保留在 `docs/renders/demon_girl/cutout/`。

### 7.2 效能（`qa_meta.json`，1280×720、gameplay 鏡頭、180 frames，Compatibility renderer，RTX 5090 D）

| 模式 | 平均 ms/frame | 約 FPS |
| --- | ---: | ---: |
| 新 3D HD（91,206 tris） | **3.28** | 305.1 |
| 新 3D Web LOD（27,163 tris） | **3.23** | 309.6 |
| 2D v2 cutout | **3.50** | 286.1 |

（同一場景不同輪量度 2D 為 2.94–3.50 ms；3D HD／Web 每輪都係 2.85–3.28 ms，同 2D 相近或略快；頭髮升級 +10.9k tris 後仍比 2D 快約 0.2 ms。）

### 7.3 Web export

- 指令：`godot --headless --path . --export-release "Web" <out>/index.html` → **exit 0**
- 輸出：`index.html`、`index.js` 276 KB、`index.wasm` 31.3 MB、`index.pck` **38.0 MB**（38,924 KB，未 gzip；Web LOD GLB gzip 後約 0.4 MB 級別）
- 已確認 `index.pck` 內含 `vesper3d_web`、`vesper3d_hd`、`vesper3d_cel`、`hair_sheen` 字串；`Vesper3DModel` 在 Web build 會 `OS.has_feature("web") == true` → 使用 `vesper3d_web.glb`（27,163 tris，同一 43 骨骨架／4 clips／11 cel 材質／hair sheen／orb fx）。
- 注意：今次 export 到 temp 目錄，**未覆蓋 `build/web`、未部署**；亦未在本輪用真瀏覽器對新 export 做 interactive smoke（LOD variant 已在桌面以 `force_lod="web"` 實測渲染＋動畫＋材質，見 `40–43` 圖與 `test_vesper3d`）。

### 7.4 Gates（headless，全部 exit 0 / 0 fail / 0 script error）

| 測試 | 結果 |
| --- | --- |
| `tools/test_vesper3d.gd`（新） | **243 pass / 0 fail** |
| `tools/test_cutout_2d.gd`（已改為新 F6 語意，2D v2 深度測試保留） | **323 pass / 0 fail** |
| `tools/test_vesper_facing.gd`（舊 3D gate） | 114 / 0 |
| `tools/test_combat_hud_layout.gd` | 46 / 0 |
| `tools/test_web_joystick.gd` | 82 / 0 |
| `tools/test_phase1.gd` | 46 / 0 |
| `tools/test_phase2.gd` | 166 / 0 |
| `tools/test_phase3.gd` | 137 / 0 |
| `tools/test_phase4.gd` | 130 / 0 |
| `tools/test_phase5.gd` | 219 / 0 |
| `tools/test_arena_bounds.gd` | 30 / 0 |
| `tools/input_melee_test.gd` | INPUT_TEST / MELEE_TEST OK |
| `tools/playtest.gd` | PLAYTEST_RESULT OK（12s, playing, hp 100） |
| `tools/qa_vesper3d.gd` | 34 captures, 0 script error |

`test_vesper3d.gd` 覆蓋：build_stats 與 GLB 檔案、HD／Web tri budget、10 部件 mesh、所有 surface 有 `COLOR_0`、全部 skinned（`skin != null`）、43 骨齊全與 parent 關係（`orb→staff→hand_R`、`hair_back_C→head`、`wing_R→chest`、`thigh_L→hips`）、4 個 clips 名稱／長度／loop 模式、cel shader＋outline `next_pass` 對應、Staff 3 surfaces 的 Orb／Gem 對應、orb 光顏色＋跟隨 orb 骨、idle 動髮、run 腿真實擺動（thigh_L 擺幅 >0.35 rad、左右腳反相）、orb 骨脈動、cast／hit override 與返回 base、override 中斷 run 後返 run、Player 移動→run、aim 唔 trigger run、cast_nova→cast、apply_damage→hit、死亡隱藏＋orb 光關、重開恢復、F6 雙向切換、Rapidist／Piercer 隱藏、Web LOD variant（27,163 tris、同 43 骨、4 clips、cel 材質）、gameplay 數值（HP 100、catch 1.32、NOVA 7s/26/4.8、aim clamp 72°、F1–F9、legacy fallback group 仍在）。

---

## 8. 已知限制 / 未完成（老實列表）

1. **美術打磨程度**：呢個係「第二版（加入逐束髮片＋髮絲細節）」— 外型、上色層次、動作已可用，但未到最終商業級精修：
   - 頭髮已改用 lens-section 逐束髮片（77 片／絲、split tips、micro strands、flyaways、angel-ring sheen）；仍有：瀏海頂部兩側略呈「beret」蓬起（face close-up 先明顯）、後腦仍以程序化髮片為主而非 alpha hair cards／curve 髮絲／per-strand normal map。
   - 未有 4K／2K UV albedo atlas、normal map、AO map（目前係 vertex colour 多層上色＋cel shader）。
   - 面部表情固定（開心微笑）；未有眨眼、受擊表情、表情 morph／材質切換。
   - 法杖爪、手指、荷葉邊等用程序化 tube／loft，有清楚形狀但未做高模雕刻級細節；布料冇 cloth simulation，全靠骨架動畫。
   - 手部為簡化 4 指＋拇指；腳趾／鞋底紋理簡化。
2. **貼圖**：現時係 **vertex colour 多層上色 + 11 材質 cel shader**，**未做 4K／2K UV albedo atlas、normal map、AO map**（規格書曾定 4K atlas；如最終要 4K 手繪貼圖，可在此模型上展開 UV 再加圖層，屬下一階段）。
3. **LOD**：Web LOD 用 Decimate collapse，非手工 retopo；近鏡 quality 比 HD 稍軟（見 `40–42`）；Web export preset 仍然 `all_resources`，所以 PCK 同時包 HD＋Web GLB（可日後在 preset exclude HD GLB 再省位）。
4. **動作**：`run` 係原地跑（實際位移依然 gameplay 控制），步頻只輕微跟 `auto_run_ratio` 加速；無 jump／walk／idle2；cast／hit 由 timer 控制 override 返回 base，冇用 AnimationTree blend tree。
5. **Web 實機 smoke**：本輪只成功 export＋確認 PCK 內容＋桌面 `force_lod="web"` 驗證，未用真瀏覽器開新 export 玩一局（受本轮時間／環境所限；完成後值得補一次 Chrome headless 截圖）。
6. **F6 持久化**：每次開遊戲預設新 3D；F6 揀 2D 不會存檔。舊 procedural 3D 只作 fallback（GLB 缺失時）唔再係 F6 一員。
7. **音效／特效**：orb 光、glow halo、cast/hit 動畫已加；未加額外粒子（例如 cast 時 orb 爆發粒子、run 腳步塵），現有 Fx 系統可日後補。
8. **未 commit／push／deploy**：全部改動仍喺工作區；並行 arena／HUD／pixel_font 等 WIP 未被覆蓋（`hud.gd` 中途被並行更新，我哋冇再改佢）。

---

## 9. 快速重跑

```powershell
# 1) 重建 HD + Web GLB（Blender 5.3）
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup `
  --python tools\blender\vesper3d\build.py -- --quality both --export --render --anim

# 2) Godot import（新 GLB）
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --headless --path . --import

# 3) Headless gates
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tools/test_vesper3d.gd
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tools/test_cutout_2d.gd

# 4) Rendered QA（34 張 + perf）
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --path . --resolution 1280x720 --script res://tools/qa_vesper3d.gd -- <output_dir>

# 5) Web export
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --headless --path . --export-release "Web" <output_dir>\index.html
```
