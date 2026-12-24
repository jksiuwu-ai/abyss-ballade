# Demon Girl 2D Cutout Character — v2 修復完成報告

日期：2026-12-24  
狀態：**v2 已取代 v1 接入 Godot（2D 拆骨 VESPER 預設；F6 切換原有 3D 備份）；未 commit / push / deploy。**  
v1 問題（殘影、不同方向造型不同、角色似卡住向右上、轉向異常）已在 v2 針對修正：改用一張一致嘅 Nano Banana 3 六格 turnaround、單一可見方向 view、刪除雙圖半透明混合、刪除整張圖繞腳旋轉、加入真正 cutout 雙腳走路動畫。

> **2026-12-25 更新**：VESPER 現已預設使用新真 3D 模型（見 `docs/reference/demon_girl_3d_report.md`）。本文所述 2D v2 cutout 改為 **F6 即時切換的備用模式**（新 3D ↔ 2D v2），機制／素材／QA 不變；`tools/test_cutout_2d.gd` 已更新至 323 checks（新 F6 語意），`tools/qa_cutout_2d.gd` 仍可獨立重跑 2D QA。

主要檔案：
- 新 master turnaround：`docs/reference/demon_girl_turnaround_sheet.png` = `assets/characters/demon_girl/turnaround_v2/sheet_raw.png`（2000×2000）
- v2 選圖記錄：`assets/characters/demon_girl/turnaround_v2/selection.json`
- Runtime rig 紋理 + manifest：`assets/characters/demon_girl/parts/views/`
- v2 QA 截圖：`docs/renders/demon_girl/cutout/`（25 張＋3 張總表＋`qa_meta.json`＋`mouse_probe.txt`）
- v1 Qwen 生成流程記錄（保留作歷史）：`tools/comfyui/workflows/demon_girl_directions.json`

---

## 0. v2 修正重點（回應你提出嘅問題）

| 你提出嘅問題 | v1 原因 | v2 修正 |
| --- | --- | --- |
| 角色有殘影 | 兩個方向立繪同時以透明度 50/50 長期混合，crossfade 拖長 | **同一時間只顯示一個方向 view**；舊 view 即時隱藏、alpha 歸零；完全冇雙圖半透明重疊 |
| 不同方向造型不同 | 每個方向各自由單張背面圖生成，identity 漂移 | 改用你提供嘅 **單張六格 turnaround sheet**：五個戰鬥方向＋正面全部由同一張圖切出，服裝／髮型／法杖／顏色一致 |
| 角色保持向右上方、轉向不正常 | `aim_-65` 舊圖近乎正背、唔係明顯左上；加埋 whole-rig pivot 繞腳歪 | 新 bins：`-72, -40, 0, +40, +72`，`-72/-40` 圖清晰向左、`+40/+72` 清晰向右；**移除 whole-rig pivot 旋轉**，只剩 active view 好輕微上半身 lean |
| 切方向時閃／跳 | 角度接近 bin 邊界時不停切換 | 加入 **hysteresis 3°**（thresholds `-56 / -20 / +20 / +56`）：由中心去最側需要 ≥ ±59°，返回要 ≤ ±56° |
| 想要移動時腳會動 | 舊版腿部只係 mesh 內小幅度旋轉，會拉絲／扭曲 | 每個方向切出 **獨立 rigid 左右腳 cutout Sprite2D**（掛喺 `leg_left` / `leg_right` Bone2D 下，畫喺身體後面）；`run` 動畫左右腳交替擺動 ±0.20 rad ＋ 交替抬高 5 px，boots 清晰移動、唔會拉絲 |

---

## 1. 實際使用模型、LoRA、節點與授權

### v2 最終角色圖（實際用於遊戲）
- 由用戶用 **Nano Banana 3** 依我哋提供嘅 prompt 生成一張 2000×2000、3×2 六格 turnaround sheet（用戶上傳，已保存到 `docs/reference/demon_girl_turnaround_sheet.png`）。冇再用 Qwen 重生成 v2 造型；Nano Banana 3 平台／模型授權未由我哋獨立覆核。
- 我哋本地後處理：
  - 6 格切圖：`aim_-72`、`aim_-40`、`aim_0`、`aim_+40`、`aim_+72`、`front`
  - 去背：ComfyUI `BiRefNetRMBG`（`BiRefNet-general`、`refine_foreground=true`、`background=Alpha`、`sensitivity=1.0`）＋連通域雜點清理
  - 正規化到 512×512 view space（角色內容高 448 px、腳底 y=492、雙腳中心 x=256）
  - 拆出 body / leg_left / leg_right / flash textures；五個後視方向 orb 中心、腿部 pivots 寫入 manifest

### v1 Qwen 流程（仍保留喺 repo 作歷史／Phase B 記錄）
- 主模型：`qwen_image_edit_2511_fp8_e4m3fn.safetensors`（SHA256 `0e5d929c…e05e391a5`）
- Text encoder：`qwen_2.5_vl_7b_fp8_scaled.safetensors`（SHA256 `cb5636d8…959c5c0b4`）
- VAE：`qwen_image_vae.safetensors`（SHA256 `a70580f0…23e023d1f`）
- 多角度 LoRA：`qwen-image-edit-2511-multiple-angles-lora.safetensors` @ 0.85（SHA256 `42426ded…5bb6765`）
- 生成設定：1024×1536、Steps 32、CFG 4.0、Euler、Simple、Denoise 1.0；冇用 Lightning、4-step 蒸餾、Q4 GGUF、Illustrious／Hassaku 生成
- 節點：`UNETLoader`、`LoraLoaderModelOnly`、`ModelSamplingAuraFlow(3.1)`、`CFGNorm`、`CLIPLoader(qwen_image)`、`VAELoader`、`LoadImage`、`ImageScale`、`TextEncodeQwenImageEditPlus`、`FluxKontextMultiReferenceLatentMethod`、`VAEEncode`、`KSampler`、`VAEDecode`、`SaveImage`
- v1 放大／去背用過：`RealESRGAN_x4plus_anime_6B.pth`（4× → Lanczos 2×，SHA256 `f872d837…155e99da`，BSD-3-Clause）；`BiRefNetRMBG`。v2 冇再用 RealESRGAN 放大（直接由 2000×2000 sheet 切格後 Lanczos 到 512 view space）。

### 授權摘要
| 元件 | 授權 |
| --- | --- |
| Qwen-Image-Edit-2511（上游＋FP8 repo） | Apache-2.0 |
| Qwen2.5-VL-7B / Comfy-Org repack | Apache-2.0 |
| Qwen multiple-angles LoRA | Apache-2.0 |
| Real-ESRGAN anime 6B | BSD-3-Clause |
| BiRefNet 模型 | 上游 `ZhengPeng7/BiRefNet` HF metadata：MIT；實際權重由第三方 `1038lab/BiRefNet` repo 下載（該 repo metadata 未標 license）→ 商業發行前要再核對 |
| ComfyUI-RMBG plugin | GPL-3.0（工具 plugin） |
| Nano Banana 3 生成圖 | 用戶生成提供；平台／模型條款需由用戶自行確認 |

> 以上非法律意見；商業發行前請自行覆核並保留 LICENSE。

---

## 2. 選圖與方向 Mapping（v1 候選歷史保留）

- v1 Qwen 候選仍保存：`assets/characters/demon_girl/directions/`（front 4、aim_-65 6、aim_-35 7、aim_+35 8、aim_+65 6＋1 archived rejected；`aim_0` 用原圖），詳細 scores/reject 原因在 `tools/comfyui/workflows/demon_girl_directions.json`。v1 已被 v2 取代，唔再用於遊戲 rig。
- v2 六格（由新 sheet 左上至右下）：

| 位置 | 用途 | 實際像素來源（`turnaround_v2/cells_rgba/`） |
| --- | --- | --- |
| 上排左 | `aim_-72`（左後極限） | `aim_-72.png` |
| 上排中 | `aim_0`（正背） | `aim_0.png` |
| 上排右 | `aim_+72`（右後極限） | `aim_+72.png` |
| 下排左 | `aim_-40`（左後 3/4） | `aim_-40.png` |
| 下排中 | `front`（正面設計參考，唔入戰鬥 aim bin） | `front.png` |
| 下排右 | `aim_+40`（右後 3/4） | `aim_+40.png` |

- 全部後視圖法杖都喺畫面右（角色右手）；正面圖法杖喺畫面左（都係角色右手），冇換手。
- Contact sheet：`assets/characters/demon_girl/turnaround_v2/cells_contact_sheet.png`（亦複製到 `docs/renders/demon_girl/cutout/direction_contact_sheet.png`）。
- 五方向 + 正面 raw cells：`turnaround_v2/cells_raw/`、去背 RGBA：`turnaround_v2/cells_rgba/`、正規化圖：`turnaround_v2/normalized/`。

---

## 3. 部件、Rig 紋理與拆骨

### Runtime rig 紋理（`assets/characters/demon_girl/parts/views/<view>/`）
每個後視方向 4 張 512×512 RGBA：
- `body_texture.png`：角色本體＋裙＋頭髮＋翼＋法杖，已擦走 static 雙腳（y≥348、腿部 x 範圍內透明）
- `leg_left_texture.png` / `leg_right_texture.png`：獨立 rigid 左右腳 cutout（保留完整襪＋靴；頂部延伸至 y=304 藏喺裙後）
- `flash_texture.png`：完整角色（身體＋腳）白色 silhouette，用於受擊閃白 overlay
- `manifest.json` 記錄每個 view：`key_angle_deg`、`orb_center`、`leg_left_pivot`、`leg_right_pivot`、`leg_split_x`、texture paths
- 部件預覽：`docs/renders/demon_girl/cutout/body_and_leg_parts_preview.png`

### 骨架（每個 view 一套 Skeleton2D，共 5 套）
- **必要骨骼（13）**：`hips`、`torso`、`head`、`hair_left`、`hair_right`、`wing_left`、`wing_right`、`arm_left`、`arm_right`、`skirt`、`leg_left`、`leg_right`、`staff`
- **輔助骨骼（3）**：`torso_aim`（torso 子）、`head_aim`（head 子）、`staff_aim`（staff 子）
- 層級：`hips → torso → torso_aim → {head → head_aim → hair_left/right, wing_left, wing_right, arm_left, arm_right → staff → staff_aim}`；`hips → {skirt, leg_left, leg_right}`
- `leg_left` / `leg_right` 嘅 rest translation 由 manifest 嘅 pivot 決定（px 約 (231–241, 335) / (266–276, 335)）

### 網格與權重
- Body mesh：32 欄 × 32 列 = **1,024 quads**／view，32 條 `Polygon2D` strips（每條 66 vertices，UV 用 pixel 座標），每 vertex 最多 4 個 normalized weights。
- Body mesh 權重只用 `torso_aim`、`head_aim`、`hair_left/right`、`wing_left/right`、`skirt`、`hips` fallback；**腿部係獨立 Sprite2D cutout**，唔再 skew 到 body mesh。
- 法杖／手臂／裙側十字架等保留喺 body texture，主要跟 `torso_aim` 剛體移動。
- 繪製次序（z_index 絕對）：`leg_left/right Sprite2D = 1` → `body Polygon2D mesh = 2` → `OrbGlow = 10` → `FlashOverlay = 20`；腿 layer 永遠喺裙後面，唔會出現「靜止舊腿」殘影。

### 動畫（每個 view 一個 AnimationPlayer）
| 動畫 | 長度／播放 | 內容 |
| --- | --- | --- |
| `idle` | 2.6 s loop | hips 呼吸浮動、torso/head 微動、頭髮／翼／裙極輕微擺動、OrbGlow scale/alpha 脈動 |
| `run` | 0.62 s loop | 身體雙重起伏、前傾、**左／右腿交替擺動 ±0.20 rad ＋ 交替抬高 5 px**、裙／髮／翼微動、OrbGlow 脈動 |
| `cast` | 0.9 s one-shot | 身體／頭微後仰、裙／髮／翼微動、OrbGlow 放大到 1.35× 並增亮 |
| `hit` | 0.5 s one-shot | 身體後仰、頭回彈、髮／裙／翼微動、Orb 縮暗、FlashOverlay 白色閃光（alpha 0.88 峰值） |

- 非腿部骨骼動畫幅度乘 0.10，避免以前網格邊緣拉絲／鋸齒；腿部係 rigid cutout，用完整幅度，移動時雙腳清晰可見。
- `OrbGlow` 係獨立 Sprite2D，掛喺 `torso_aim`，可獨立 pulse；`FlashOverlay` 係白色 silhouette overlay。

---

## 4. Aim 轉向、SubViewport、Sprite3D、F6

- **Aim 角度**：沿用原本 `clamp_aim_direction()`，±72° 上限不變（冇改 gameplay）。`aim_deg = atan2(aim_dir.x, -aim_dir.y)`。
- **Bins / thresholds / hysteresis**：
  - keys：`-72°`（`aim_-72`）、`-40°`（`aim_-40`）、`0°`（`aim_0`）、`+40°`（`aim_+40`）、`+72°`（`aim_+72`）
  - 邊界：`-56°`、`-20°`、`+20°`、`+56°`；hysteresis `3°`（中心轉去最側要 |angle| ≥ 59° 才入最側 bin；返中心要 |angle| ≤ boundary − 3°）
  - **任何時間只有一個 view visible**（active `modulate.a=1`，其他 `visible=false`、alpha 0）；冇 crossfade、冇殘影
  - 大角度跳躍逐個 bin 計算，但同一 frame 完成所有跨過嘅邊界，只切換一次可見 view
  - Active view 內再加好輕微上半身 lean：`torso_aim` position x = d×0.10 px、rotation = d×0.08°；`head_aim` position x = d×0.04 px、rotation = −d×0.05°（d = aim − 該 bin key，clamp ±24°）；**冇 whole-rig pivot 旋轉**
- **SubViewport**：512×512、`transparent_bg=true`、`disable_3d=true`、`render_target_update_mode=ALWAYS`（3D 備份模式 `DISABLED`）。
- **Sprite3D**：`CutoutSprite3D` billboard、`shaded=false`、`double_sided=true`、`alpha_cut=DISABLED`、`pixel_size=3.90/448`、`offset=(0,236)` 腳底對齊原點；`CutoutSoftShadow` 2.35×2.35 radial gradient 地面柔和圓形陰影。
- **F6**：`CombatInput` action `debug_cutout_2d=KEY_F6` → `HUD._debug_action_for_key(KEY_F6)="cutout_toggle"` → `CombatScene.handle_debug_action("cutout_toggle")` → `Player.toggle_cutout_mode()`（float text「2D 拆骨模式」／「3D 備份模式」＋sfx）。預設 2D；2D 模式下舊 3D Vesper 組 park 到 y=-1000、3D 燈隱藏；F6 關 2D 時 3D 組返回原點；Rapidist／Piercer 照舊 legacy 3D；F1–F5、F7–F9 不變。
- **移動動畫**：`Player._update_cutout_visual()` 每 frame 傳 `aim_deg` 與 `moving`（`moving_amount > 0.06 or auto_run_ratio > 0.1`）畀 rig；`run` 只跟移動狀態，唔跟 aim；cast 由 `cast_nova()`、hit 由 `apply_damage()` 觸發；死亡／重開由 `_apply_cutout_visibility()` / `reset_state()` 處理。

### 修改／新增程式
- 改：`scripts/combat/player.gd`、`scripts/combat/combat_input.gd`、`scripts/combat/hud.gd`、`scripts/combat/combat_scene.gd`
- 重寫：`scripts/combat/cutout/demon_girl_view_rig.gd`、`scripts/combat/cutout/demon_girl_cutout_rig.gd`
- 新增 v2 工具：`tools/cutout/build_demon_girl_v2_rig.py`
- 更新測試／QA：`tools/test_cutout_2d.gd`、`tools/qa_cutout_2d.gd`
- v2 資源：`assets/characters/demon_girl/turnaround_v2/**`、`assets/characters/demon_girl/parts/views/**`（舊 `directions/`、`parts/front_set/`、`views` v1 已被取代／保留作歷史）

---

## 5. 驗收：截圖、A/B、效能與測試

### 截圖（`docs/renders/demon_girl/cutout/`）
- 戰鬥中五方向：`01_gameplay_aim_left_extreme.png`（-72）、`02_gameplay_aim_left_front.png`（-40）、`03_gameplay_aim_forward_idle.png`（0）、`04_gameplay_aim_right_front.png`（+40）、`05_gameplay_aim_right_extreme.png`（+72）
- 戰鬥中動作：`06_gameplay_idle.png`、`07_gameplay_run_stepA.png`（左腳擺出）、`08_gameplay_run_stepB.png`（右腳擺出）、`09_gameplay_cast.png`、`10_gameplay_hit.png`
- 近鏡：`11_closeup_idle_forward.png`、`12_closeup_aim_left_extreme.png`、`13_closeup_aim_left_front.png`、`14_closeup_aim_right_front.png`、`15_closeup_aim_right_extreme.png`、`16_closeup_run_stepA.png`、`17_closeup_run_stepB.png`、`18_closeup_cast.png`、`19_closeup_hit.png`
- F6 A/B：`20_ab_closeup_2d_current.png`、`21_ab_closeup_3d_backup.png`、`22_ab_closeup_2d_restored.png`、`23_ab_gameplay_2d_current.png`、`24_ab_gameplay_3d_backup.png`、`25_ab_gameplay_2d_restored.png`
- 總表：`direction_contact_sheet.png`、`body_and_leg_parts_preview.png`、`turnaround_sheet.png`、`sheet_gameplay.png`、`sheet_closeups.png`、`sheet_ab_f6.png`；`qa_meta.json`。
- 真實滑鼠投影 probe 記錄：`mouse_probe.txt`（左游標 → `aim_-72`、只顯示 `aim_-72`；中 → `aim_0`；右 → `aim_+72`，只得一個 view）。

### 效能（v2 QA 實測）
- 1280×720、150 frames 平均：
  - 2D cutout：**3.46 ms/frame（約 289.0 FPS）**
  - 3D 備份：**3.34 ms/frame（約 299.5 FPS）**
  - 差約 **+0.12 ms/frame（約 3.5%）**；正常 vsync 下唔明顯。

### 自動測試（全部 exit=0，0 FAIL）
| 測試 | 結果 |
| --- | --- |
| `tools/test_cutout_2d.gd`（v2 更新） | **311 pass / 0 fail** |
| `tools/test_vesper_facing.gd`（舊 3D gate） | 114 / 0 |
| `tools/test_combat_hud_layout.gd` | 46 / 0 |
| `tools/test_web_joystick.gd` | 82 / 0 |
| `tools/test_phase1.gd` | 46 / 0 |
| `tools/test_phase2.gd` | 166 / 0 |
| `tools/test_phase3.gd` | 135 / 0 |
| `tools/test_phase4.gd` | 130 / 0 |
| `tools/test_phase5.gd` | 219 / 0 |
| `tools/test_arena_bounds.gd` | 30 / 0 |
| `tools/input_melee_test.gd` | 無 FAIL／ERROR |
| `tools/qa_cutout_2d.gd` | 25 張 capture，log 無 SCRIPT ERROR |

---

## 6. 細節保留、限制與未完成事項

### 保留到
- 一致角色設計：黑長直髮＋灰色高光帶／微紫 sheen、紫角×2、蝙蝠翼、露肩深灰紫洋裝、背面交叉綁帶、蝴蝶結、鐘形袖、多層荷葉邊裙、裙側十字架吊飾、大腿襪、扣帶短靴、黑爪杖頭＋洋紅光球＋粉紅寶石；正面：姬髮式瀏海、紫眼、腮紅、choker、正面交叉綁帶。六格造型／比例／法杖手一致。
- 方向清晰：`aim_-72` 明顯左轉 profile、`aim_-40` 左後 3/4、`aim_0` 正背、`aim_+40` 右後 3/4、`aim_+72` 明顯右轉 profile。
- 冇殘影：實作同 QA 確認任何時候最多只有一個方向 view 可見。
- 移動時雙腳會擺動／抬起：`run` 左右腳交替（`07/08`、`16/17` 可見）。

### 已知限制
- **腿部係整條 rigid cutout**（唔係大腿／小腿兩段膝彎）；側面方向雙腳在圖中本身有重疊，切件用垂直 seam 分開，移動時 boot 邊緣可能有輕微重疊位變形，但 QA 近鏡未見透明窿或分離；可日後升級做大腿＋小腿兩段。
- **獨立髮絲／翼／裙擺擺動非常輕微**（rotations ×0.10），避免網格拉絲；`torso_aim/head_aim` residual 亦只 ±2° 內。視覺改善以乾淨為主，唔係大幅 Live2D 飄動。
- **法杖／右臂冇獨立 cutout 旋轉**：法杖 pixel 跟 body 嘅 `torso_aim` 剛體移動；連續跟瞄主要靠五方向 bin 切換＋active view 輕微 lean，並非逐件法杖獨立旋轉。`arm_left/arm_right/staff/staff_aim` 骨存在及有 tracks，但最終 mesh 冇 arm/staff 權重。
- **v2 由 Nano Banana 3 生成**，非原本 Qwen Phase B 流程；原本 Qwen v1 方向圖／零件仍在 `directions/` 同 `parts/front_set/` 作歷史，唔再被 Godot 使用。`tools/comfyui/workflows/demon_girl_directions.json` 記錄嘅係 v1 Qwen 流程。
- **F6 狀態不持久化**：每次開遊戲預設 2D；舊 `tools/qa_vesper.gd` 未改寫，預設會拍到 2D 版；正式 QA 用 `tools/qa_cutout_2d.gd`。
- Blender 3D Phase B–C 未完成／未接入；F6 3D 備份係原有 procedural 3D VESPER。
- 未 commit、未 push、未部署；並行 arena WIP 未被覆蓋。

---

## 7. 快速重跑

```powershell
# v2 rig 紋理（需要 turnaround_v2/cells_rgba 已存在；如重新去背可用 build_demon_girl_v2_rig.py 前先做 BiRefNet matte）
python tools/cutout/build_demon_girl_v2_rig.py

# Headless gate (v2)
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tools/test_cutout_2d.gd

# Rendered QA (v2, 25 shots)
& 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' --path . --resolution 1280x720 --script res://tools/qa_cutout_2d.gd -- 'C:\Users\user\AppData\Local\Temp\opencode\abyss_ballade_cutout_qa_v2'
```
