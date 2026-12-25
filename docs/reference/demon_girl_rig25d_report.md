# VESPER 2.5D 方向式骨架 Rig（Plan B：3D 導航 → 2D 重繪）— Phase P0/P1 進度報告

日期：2026-12-25  
狀態：**Phase P0/P1.6 + P2a 完成（3D 導航模板 → Qwen 重繪 → 5 方向 final → 2048² 錨點對位 → 法杖／翼統一 → 大小平衡 → Godot 原生 `VesperRig25D` 5 方向 procedural rig＋92/0 test＋11 張 QA）**；Player 整合／Skeleton2D 分層 skinning 未做。未 commit / push。

## 0. 一頁摘要

| 項目 | 結果 |
| --- | --- |
| 路線 | B：用現有原創 3D VESPER rig 出 7 個方向（-72/-48/-24/0/+24/+48/+72）嘅 2D 導航模板（flat 色、線稿、normal、depth、部件 solo 分層、anchors）→ 本地 ComfyUI **Qwen-Image-Edit-2511** 重繪成 2D 插畫 |
| 方向一致性 | 7 個方向由 3D 精確旋轉（每 24°）；法杖永遠喺畫面右（角色右手）；角度無重複、無 drift |
| 模板解像度 | 2048×2048；角色高 1700px、腳底 baseline y=1900、腳中心 x=1024；正交感正交投影 |
| 分層 | 每方向 13 個 solo RGBA pass（Head、Hair、Horns、Body、Dress、Sleeves、Legs、Boots、Wings、Staff + Staff_shaft/Staff_orb/Staff_gem）；solo pass 等於自動「揭開遮擋物」→ 遮住嘅位唔使 inpaint |
| 錨點 | `manifest.json` 每方向 43 骨 head/tail 2D 像素座標 + orb_center / staff_bottom / staff_top |
| 重繪（7 方向，本地） | `restyle_rear_v2.txt` seed 101 跑齊 7 方向：m72／m48／m24／0／p24 保持背面視角＋法杖右側 OK；p48 出現「雙 orb」、p72 未轉夠右 → 專用 `restyle_p48_v3.txt`／`restyle_p72_v3.txt`（明確角度、單一法杖／單一 orb、雙翼、長髮）seed 202 修正成功；**7 方向 final picks 已揀好**（`build/rig25d/restyle_final/`） |
| 逐層重繪測試（aim_0） | Hair／Dress／Staff 三個 solo guide 各自 Qwen 重繪：畫質高、遮住位完整（無遮擋）；但 AI 會**重新設計輪廓／細節**（唔完全跟 guide），量產前要加 silhouette 鎖或做重對位 |
| P1.5 統一修正（2026-12-25） | 發現舊 `aim_0` 係「短髮細翼」唔同設計、`p48/p72` 底部裁切 → v4（多參考失控）、v5（照抄 m24 側面，棄用）、**v6 成功**：`aim_0` 改用原畫正背 guide 單圖 polish（v6a，裁黑邊補白）、`p72`／`p48` 用 padded outpaint 補齊靴底同杖尖（v6d／outpaint s1414）；7 方向 final 重新揀好 |
| 2048 對位 | `normalize_finals.py`：白底去背 RGBA → 以「頭頂→靴底高度＋靴帶中線 x」對位到 2048² 模板座標（manifest 錨點同一座標系）；7 張 frame 高度 **1700–1702px**、top y≈200、bottom y≈1900–1901、與 3D guide IoU 0.66–0.74（差異來自 AI 重畫輪廓）；輸出 `build/rig25d/frames/<view>.png` |
| **方向精簡 7→5（2026-12-25）** | Qwen 重繪令 ±24 同 ±48 收斂成同一個視覺角度（±24 都變咗 ±40° 後側 3/4）→ 棄用 `aim_m24`／`aim_p24`，**正式方向改為 5 個：`aim_m72, aim_m48, aim_0, aim_p48, aim_p72`（-72/-48/0/+48/+72）**；bin 邊界 **-60/-24/+24/+60**、hysteresis 3°、lean ±12° 補償中點殘餘角；frames 輸出 `build/rig25d/frames5/`＋`docs/renders/demon_girl/rig25d/frames5/` |
| **道具統一（法杖，2026-12-25）** | 5 方向法杖設計各異 → 建 canonical 法杖（`canon/staff_ref.png` / `staff_master_rgba.png`，新月爪＋粉紅 orb＋寶石＋尖尾）→ 每方向以 Qwen **masked inpaint**（`--mask`，`LoadImageMask`+`SetLatentNoiseMask`）移除舊杖（遮罩外只 0.02% 像素變）→ `unify_props.py staff-comp` 將 canonical 杖沿舊軸線合成（杖尖對齊舊杖位置、長度＝0.8×3D guide 杖長、手指保留在杖前）。`aim_m48` 遮罩要追蹤彎曲杖身（v3 先成功） |
| **大小平衡（2026-12-25）** | Qwen 原始 final framing 差 17%（m72/m48 身高~1010px；aim_0/p48/p72 ~860px）→ `normalize_finals.py` 加 landmark 對位（horn top→sole = 1700px、sole y=1900、靴帶中線 x）＋ **size-balance k**（head_width/body_height 相對比例混合，±3% 上限）→ `frames5`（由 staffed 圖）body height **1687–1712px**、head width **632–641px**、sole y 全 1900 |
| **翼／法杖統一（2026-12-25）** | 法杖：canonical 法杖（新月爪＋粉紅 orb＋寶石）→ Qwen masked inpaint 移除舊杖 → `unify_props.py staff-comp` 沿舊軸線合成（杖尖錨定舊杖尖）→ 5 方向同一法杖。翼：手工翼區遮罩 + Qwen masked inpaint（`canon/wings_ref.png` 參考）→ 遮罩外 ≤0.03% 改變，m48 翼色統一為深紫＋洋紅邊，其餘方向微調；m72 翼仍偏粉紅（未完全一致）。最終 1024：`build/rig25d/unify/staffed_final/` |
| **P2a Godot 2.5D rig（2026-12-25）** | `scripts/combat/rig25d/vesper_rig25d.gd`（`class_name VesperRig25D`）：載入 5 張 2048² frame（`assets/characters/demon_girl/rig25d/`）＋ `rig25d_manifest.json`（per-view key angle、orb 中心／半徑、feet center、sole y）；單一可見 view＋方向狀態機（boundaries **-60/-24/+24/+60**、hysteresis 3°、`view_changed` signal）；residual lean（±12° clamp、visual factor 0.55 繞腳 pivot 旋轉）；procedural idle（呼吸＋orb pulse）／run（bounce＋sway）／cast（orb boost＋hop）／hit（白閃光＋shake）；additive orb glow 錨定每方向 orb；`test_rig25d.gd` **92 pass / 0 fail**；`qa_rig25d.gd` 出 11 張 512² QA（`docs/renders/demon_girl/rig25d/qa/sheet_rig25d_qa.png`） |
| 檔案 | 工具 `tools/rig25d/`；模板 `build/rig25d/templates/<view>/`（150 MB，build 已 gitignore）；QA 圖 `docs/renders/demon_girl/rig25d/{templates,restyle,frames,frames5,unify,qa}/`；重繪結果 `build/rig25d/restyle_v2|v3|v4|v5|v6|final/`、`restyle_layers/`；對位 frames `build/rig25d/frames/`（7 方向歷史）、`build/rig25d/frames5/`（5 方向正式）；統一資產 `build/rig25d/canon/`、`build/rig25d/unify/`；Godot rig `scripts/combat/rig25d/vesper_rig25d.gd`＋`assets/characters/demon_girl/rig25d/{frames/*.png,rig25d_manifest.json}` |

## 1. 工具（`tools/rig25d/`）

| 檔案 | 用途 |
| --- | --- |
| `render_3d_templates.py` | Blender 5.3 headless：重建 HD 3D VESPER（rest pose）→ 固定正交相機 → 逐方向旋轉 → 出 `color.png`（flat vertex colour emission）、`normal.png`、`depth.png`、`layers/<part>.png`（13 solo，Staff 用透明材質分 shaft/orb/gem）＋ `manifest_render.json`（錨點、部件 y 深度排序） |
| `postprocess_templates.py` | 系統 Python（numpy+Pillow）：由 depth + normal + silhouette 做 edge detection 出 `lineart.png`、`preview_flat_lineart.png`、`color_on_white.png`；合併 manifest；出 7 方向總表＋layers 總表 |
| `restyle_with_qwen.py` | 經 ComfyUI HTTP API 呼叫本地 `qwen_image_edit_2511_fp8_e4m3fn` + Qwen2.5-VL + Qwen VAE，image1=3D 導航模板、image2（及可選 image3，`--refs`）=參考格，出重繪結果；可指定 prompt／seeds／size／steps |
| `normalize_finals.py` | 系統 Python：Qwen final（1024² 白底）→ 去背 RGBA（flood-fill 白底＋移除大塊封閉白洞＋1px 羽化）→ 以 landmark（content 高度＝頭頂至靴底／杖尖、top y、靴帶中線 x）線性縮放平移貼上 2048² 模板畫布 → 出 `frames/<view>.png`、`normalization.json`、7 方向 frame 總表＋紅綠疊 guide 對位圖 |
| `prompts/restyle_rear_v2.txt` | 實測有效嘅「鎖死背面」通用重繪 prompt（7 方向 seed 101） |
| `prompts/restyle_p48_v3.txt`、`restyle_p72_v3.txt` | p48（rear-right 3/4、單一 staff/orb、雙翼）／p72（右轉 72°、右側臉、單一 staff/orb）專用修正 prompt |
| `prompts/restyle_p48_v4.txt`、`restyle_p72_v4.txt` | v3 + 四邊留白／完整入鏡 framing（p48 s808 白底留白成功但頭髮有白斑；p72 設計走樣） |
| `prompts/restyle_aim0_v4.txt` | 多參考（m24+p24）正背重繪 prompt（v4 4 seeds 全部失敗：庭園背景／雙角色／模糊） |
| `prompts/restyle_aim0_v5a.txt`、`restyle_aim0_v5b.txt` | 單參考 m24 嘅正背重繪／原畫 guide polish（v5 全部照抄 m24 左轉側面，棄用） |
| `prompts/restyle_aim0_v6a.txt` | **成功**：只用原畫 `cells/aim_0.png` 方圖做 guide、唔加參考，叫 Qwen polish／upscale（保持正背＋長髮＋雙翼＋綁帶）；輸出左右黑邊已裁走補白 |
| `prompts/restyle_p72_outpaint.txt` | **成功**：把底部被裁嘅 final 縮細留白做 guide，叫 Qwen 向下補完靴底／杖尖（p72 v6d、p48 outpaint 共用） |
| `prompts/restyle_p72_v6c.txt` | 3D guide p72 + `mirror_refs/aim_m72_mirror.png` 鏡像設計參考（v6c 失敗：米色背景、側面、裁切，棄用） |
| `prepare_layer_guides.py` | 將 solo 部件 RGBA pass 裁切放大成 1024² 白底方形 guide（Hair／Dress／Staff…），並寫 `crop.json`（bbox／原點／比例）以便日後對位貼返 2048 模板；`aim_0_cell_guide.png`（原畫正背方圖）、`aim_p48_padded.png`／`aim_p72_padded.png`（outpaint 用留白 guide）都放喺 `build/rig25d/layer_guides/` |
| `build_restyle_sheets.py` | 整理 7 方向 final／guide-vs-result／逐層重繪對比總表，歸檔到 `docs/renders/demon_girl/rig25d/restyle/` |
| `unify_props.py` | 道具統一工具：`staff-prep`（canonical 法杖 RGBA cutout＋5 方向舊杖移除遮罩）、`staff-comp`（把 canonical 杖 warp 到每方向舊軸線、杖尖對齊舊杖尖、目標長度 0.8×3D guide 杖長、還原手指遮蓋）→ 出 `build/rig25d/unify/staffed/`＋對比表 `docs/renders/demon_girl/rig25d/unify/sheet_staff_unify_compare.png` |
| `prompts/canon_staff.txt`、`canon_wings.txt` | 用 3D solo Staff／Wings pass 做 guide、`final_aim_0` 局部做設計參考，生成 canonical 法杖／雙翼（`build/rig25d/canon/out/`） |
| `prompts/edit_staff_unify.txt`、`edit_wings_unify.txt` | 全圖 Qwen edit 直接改設計（測試失敗：會重畫額外大法杖／大翼、角色漂移，棄用） |
| `prompts/remove_staff_inpaint.txt` | **成功**：masked inpaint 移除舊法杖（背景變白、遮住位補回裙／髮／手） |
| `prompts/redraw_wings_inpaint.txt` | masked inpaint 只重畫翼區（用 `canon/wings_ref.png` 做設計參考） |
| `prompts/layer_hair.txt`、`layer_dress.txt`、`layer_staff.txt` | 逐層重繪測試 prompt |
| `build_rig25d_assets.py` | 由 `frames5` 複製 5 張 2048² frame → `assets/characters/demon_girl/rig25d/frames/`；計 per-view orb 中心／半徑（沿用 staff-comp 公式）、feet center x、sole y、body height → `rig25d_manifest.json` |
| `scripts/combat/rig25d/vesper_rig25d.gd` | **Godot 原生 2.5D rig**（Node2D，`class_name VesperRig25D`）：5 方向 view、狀態機、lean、procedural idle/run/cast/hit、orb glow、hit flash；API：`rig_ready / set_aim_deg / set_motion / play_cast / play_hit / force_animation / reset_state / get_*` |
| `tools/test_rig25d.gd` | Headless gate test（SceneTree）：結構、方向 bin／hysteresis、lean、anim、orb glow、flash、reset、API（**92 pass / 0 fail**） |
| `tools/qa_rig25d.gd` | 渲染 QA：512×512 SubViewport 出 5 方向 idle＋lean×2＋run＋cast＋hit×2 共 11 張 PNG |

重跑指令：

```powershell
# 1) 7 方向模板（約 34 秒）
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup `
  --python tools\rig25d\render_3d_templates.py -- --views all --size 2048 --out build\rig25d\templates
# 2) 線稿＋manifest＋總表
python tools\rig25d\postprocess_templates.py --dir build\rig25d\templates --sheets docs\renders\demon_girl\rig25d\templates
# 3) Qwen 重繪 POC（每張約 2 分鐘）
python tools\rig25d\restyle_with_qwen.py --view aim_0 --prompt-file tools\rig25d\prompts\restyle_rear_v2.txt `
  --guide build\rig25d\templates\aim_0\preview_flat_lineart.png `
  --ref assets\characters\demon_girl\turnaround_3d_ref\cells\aim_0.png --seeds 101,303 --size 1024 --steps 28 --out build\rig25d\restyle_v2
# 4) P1.5 重繪（final picks 來源）
python tools\rig25d\restyle_with_qwen.py --view aim_0_v6a --prompt-file tools\rig25d\prompts\restyle_aim0_v6a.txt `
  --guide build\rig25d\layer_guides\aim_0_cell_guide.png --seeds 1414 --size 1024 --steps 28 --out build\rig25d\restyle_v6
python tools\rig25d\restyle_with_qwen.py --view aim_p48_outpaint --prompt-file tools\rig25d\prompts\restyle_p72_outpaint.txt `
  --guide build\rig25d\layer_guides\aim_p48_padded.png --ref assets\characters\demon_girl\turnaround_3d_ref\cells\aim_+40.png --seeds 1414,1515 --out build\rig25d\restyle_v6
python tools\rig25d\restyle_with_qwen.py --view aim_p72_v6d --prompt-file tools\rig25d\prompts\restyle_p72_outpaint.txt `
  --guide build\rig25d\layer_guides\aim_p72_padded.png --ref assets\characters\demon_girl\turnaround_3d_ref\cells\aim_+40.png --seeds 1414 --out build\rig25d\restyle_v6
# 5) 2048² 錨點對位 frames（約 12 秒）
python tools\rig25d\normalize_finals.py --finals build\rig25d\restyle_final --out build\rig25d\frames --sheets docs\renders\demon_girl\rig25d\frames
```

## 2. 模板規格（`build/rig25d/templates/`）

- `canvas`: 2048×2048；`content_height_px`: 1700；`baseline_y_px`: 1900；`center_x_px`: 1024；`px_per_world_unit`: 438.639。
- 角度：`aim_m72=-72°、aim_m48=-48°、aim_m24=-24°、aim_0=0°、aim_p24=+24°、aim_p48=+48°、aim_p72=+72°`（`aim_deg` 負 = 角色面向畫面左）。
- 每 view 目錄：
  - `color.png`（RGBA flat 色）、`normal.png`（世界法線）、`depth.png`（線性景深）、`lineart.png`、`preview_flat_lineart.png`、`color_on_white.png`
  - `layers/`：`Head、Hair、Horns、Body、Dress、Sleeves、Legs、Boots、Wings、Staff、Staff_shaft、Staff_orb、Staff_gem`（solo RGBA；遮擋物隱藏）
  - manifest 內 `layers[].draw_rank`（按該視角平均深度排嘅 back-to-front 次序）、`anchors_px.bones`（43 骨 head/tail 像素座標）、`anchors_px.points`（orb_center / staff_bottom / staff_top）
- 例（aim_0）：`hips [1024, 1379.9]`、`head [1024, 1042.2]`、`hand_R [1346.4, 1333.9]`、`hand_L [717.0, 1406.3]`、`orb [1499.9, 713.2]`、`foot_L [940.7, 1783.5]`、`foot_R [1107.3, 1783.5]`、`orb_center [1499.9, 713.2]`、`staff_bottom [1230.2, 1891.0]`。
- 註：現時「部件」係 3D build 嘅 10 個 object（Hair 未拆前髮／後髮／側髮、Dress 未拆裙／綁帶等）；P2 量產前會再加 sub-part pass（可從 3D 以頂點組／材質拆開）。

## 3. Qwen 重繪（7 方向）與逐層重繪測試（本地）

### 3.1 7 方向重繪流程與結果（1024²、28 steps、cfg 4.0，約 116–120 秒／張）

1. **v1（aim_0）**：prompt 提到「big violet eyes、soft blush、gentle smile」→ 兩個 seed 都自動轉咗**正面**，失敗（留作反面教材）。
2. **v2（`restyle_rear_v2.txt`，seed 101，7 方向）**：明確鎖「Image 1 = 背面 layout、唔好畫臉／眼、角色背向鏡頭」→ 7 方向全部保持背面／後側視角、法杖喺畫面右、七項設計元素（蝴蝶結、露背綁帶、翼、角、荷葉邊裙、襪靴、法杖 orb）大致在。
   - ✅ 可用：`aim_m72`（左側面＋左眼）、`aim_m48`（左後 3/4）、`aim_m24`（左後微轉）、`aim_0`（正背）、`aim_p24`（右後微轉）
   - ❌ 要修：`aim_p48` 出現**兩個法杖頭／兩個 orb**；`aim_p72` 變成接近正背、右轉唔夠
3. **v3 修正（`restyle_p48_v3.txt`／`restyle_p72_v3.txt`，seed 202、303）**：
   - `aim_p48_s202`：右後 3/4、右臉頰 hint、雙翼、**單一法杖／單一 orb** ✓（s303 角度偏左，棄用）
   - `aim_p72_s202`：右轉 72° 近右側面、右眼可見、右手持杖、單一 orb、翼可見 ✓（s303 露出雙眼似正面 3/4，棄用）

### 3.2 Final picks（`build/rig25d/restyle_final/` → `docs/renders/demon_girl/rig25d/restyle/final_<view>.png`）

| 方向 | 來源（`build/rig25d/restyle_final/`） | 角度 check | 備註 |
| --- | --- | --- | --- |
| `aim_m72` | restyle_v2 `aim_m72_s101` | 左側面、左眼可見 | 不變 |
| `aim_m48` | restyle_v2 `aim_m48_s101` | 左後 3/4、左臉頰 hint、雙翼 | 不變 |
| `aim_m24` | restyle_v2 `aim_m24_s101` | 左後微轉 | 不變 |
| `aim_0` | **restyle_v6 `aim_0_v6a_cropped`**（原畫正背 guide 單圖 polish，裁黑邊補白） | 正背、長髮到腰、雙翼、頸後蝴蝶結＋交叉綁帶＋腰蝴蝶結、右手法杖右側 | 取代舊 v2 短髮細翼版 |
| `aim_p24` | restyle_v2 `aim_p24_s101` | 右後微轉、右耳 hint | 不變 |
| `aim_p48` | **restyle_v6 `aim_p48_outpaint_s1414`**（原 v3 s202 留白再補完靴底／杖尖） | 右後 3/4、右臉頰 hint、雙翼、單一 orb、四邊留白 | s1515 出現多餘尾巴棄用；v4 s808 頭髮有白斑、s909 三隻角，棄用 |
| `aim_p72` | **restyle_v6 `aim_p72_v6d_s1414`**（原 v3 s202 留白再補完靴底／杖尖） | 右轉 72°、右眼可見、右手持杖、單一 orb、四邊留白 | v4 s808/s909 設計走樣棄用 |

- QA 總表：`docs/renders/demon_girl/rig25d/restyle/sheet_restyle_7dir_final.png`（7 方向 final）、`sheet_restyle_7dir_pairs.png`（上排 3D guide／下排重繪）、`compare_aim_0_v2_rear_ok.png`（v2 對比）、`compare_aim_0_v1_front_flip.png`（v1 翻車）、`v3_candidates_p48_p72.png`、`v4_p48_p72_candidates.png`、`v5_aim0_cloned_m24_rejected.png`、`v6_aim0_p72_candidates.png`、`v6_p48_outpaint_candidates.png`。
- 7 張 final 全部**四邊留白、無裁切、白底**（1024²）；`aim_0` 由原畫正背格 polish，所以線條／色調同 m24/p24/p48 稍有分別，但設計（長髮、雙翼、綁帶、腰蝴蝶結、十字架、右手法杖）已同其他方向一致。
- **方向精簡後（見 3.5）**：正式只用 5 張 — `aim_m72`, `aim_m48`, `aim_0`, `aim_p48`, `aim_p72`；`aim_m24`／`aim_p24` 保留存檔但唔入 frames5／rig。

### 3.3 逐層重繪測試（aim_0：Hair／Dress／Staff）

- Guide：`prepare_layer_guides.py` 將 solo RGBA pass 裁切＋白底＋1024²（`build/rig25d/layer_guides/aim_0/`，`crop.json` 記錄 bbox／原點／比例）。
- Prompt：`layer_hair.txt`／`layer_dress.txt`／`layer_staff.txt`（「只畫該部件、白底、保持相同 silhouette 與位置、跟參考風格」）；seed 101，各 1 張，約 116 秒／張。
- 結果（`build/rig25d/restyle_layers/` → `docs/renders/demon_girl/rig25d/restyle/layer_*.png`、`sheet_layer_restyles.png`）：
  - **Hair**：變成一束完整長髮圖層（灰高光帶、粉紅漸層髮尾、髮絲線）— 畫質高、完整無遮擋 ✓；但髮型輪廓被重新設計（更長、兩側外翻、唔同 guide 嘅尖刺髮尾）。
  - **Dress**：完整裙子圖層（束腰綁帶、腰後大蝴蝶結＋長飄帶、多層荷葉邊、四條十字架鏈）— 細節比 guide 更豐富 ✓；但裙長／荷葉邊數／十字架數量同位置同 guide 有差。
  - **Staff**：完整法杖（爪形杖頭＋洋紅 orb＋粉紅寶石＋杖身）— 質感好 ✓；但杖頭由「新月爪」變成「三爪皇冠」、杖身長度／傾角有變。
- 結論：**逐層重繪可行、畫質達標、遮住位自然完整**，但 Qwen Edit 係「instruction edit」唔係結構鎖定，會重新設計輪廓；如直接採用，每層要再做一次「重對位／縮放貼返 3D anchor」，或者改做「3D guide 線稿為底 + AI 只上色」嘅混合 prompt／人手 paint-over。下一步 P2 要先解呢個（例如逐層用同一 seed + guide 加強「keep exact silhouette」措辭，再以 `crop.json` 對位）。

### 3.4 P1.5：aim_0 統一／p48,p72 裁切修復（v4–v6）＋ 2048² 對位

背景：7 方向 v2/v3 出齊後發現 (1) `aim_0` 係短髮細翼版，同其他 6 張唔似同一設計；(2) 7 張都被 Qwen 放大填滿畫布（`aim_p24` 只有 882px 高），`p48/p72` 底邊被裁（靴底／杖尖貼出界）。

| 嘗試 | 設定 | 結果 |
| --- | --- | --- |
| v4 `aim_0`（s404/505/606/707） | 3D guide + `--refs final_m24,final_p24` 兩張參考 + v4 prompt | ❌ 全部失敗：庭園背景／雙角色+棋盤格／模糊背景；**多參考會令 Qwen 失控** |
| v5 `aim_0`（v5a/v5b，s1212/1313） | 單參考 `final_m24`（3D guide 或原畫 guide） | ❌ 4 張都幾乎係 `final_m24` 嘅複製（左轉側臉）→ 角度重複，棄用 |
| v4 `p48`（s808/909） | v3 prompt + 留白 framing | s808 白底完整但頭髮有兩塊白色污漬；s909 多咗第三隻角 → 棄用 |
| v4 `p72`（s808/909） | 同上 | 設計走樣（杖頭變彎刀刃、頭頂粉紅條紋、過度 Q 版）→ 棄用 |
| **v6 `aim_0_v6a`**（s1414） | **只用原畫 `cells/aim_0.png` 裁切放大成 1024² 方圖做 guide、唔加參考** + `restyle_aim0_v6a.txt`（明確列出長髮／雙翼／綁帶／法杖等設計） | ✅ 正背面、長髮到腰、雙翼、頸後蝴蝶結＋綁帶＋腰蝴蝶結、右手法杖＋單一 orb；輸出左右有黑邊 → 裁走黑邊補白成 1024² → **新 `aim_0` final** |
| v6 `aim_0_v6b`（s1414） | 3D guide + 原畫方圖 ref + v5a prompt | ✅ 正背白底完整（備用）；但長髮遮住背部睇唔到綁帶／頸後蝴蝶結，法杖較簡化 → 未採用 |
| v6 `p72_v6c`（s1414） | 3D guide p72 + `mirror_refs/aim_m72_mirror.png`（M2 鏡像參考） | ❌ 米色背景、變咗右側面望鏡頭、裁切；鏡像參考未 work |
| **v6 `p72_v6d`**（s1414） | 原 v3 s202 縮細留白做 guide（`aim_p72_padded.png`）+ `restyle_p72_outpaint.txt` 向下補完靴底／杖尖 | ✅ 保留原設計、靴底＋杖尖完整、四邊留白 → **新 `aim_p72` final** |
| **v6 `p48 outpaint`**（s1414/1515） | 同上做法（`aim_p48_padded.png`） | ✅ s1414 完整＋留白（**新 `aim_p48` final**）；s1515 多咗條尾巴，棄用 |

**2048² 錨點對位（`normalize_finals.py`）**：
- 白底去背：border flood-fill 去白底（含大塊封閉白洞移除）→ RGBA + 1px 邊緣羽化。
- 對位：用 landmark fit（唔用 IoU 最佳化，避免 AI 輪廓差異令角色縮細）— `scale = 模板 content 高度(1700px) / restyle content 高度`；`y` 對齊模板頂 y0=200；`x` 用「靴帶（底部 14%）中線」對齊模板靴帶中線。
- 結果（`docs/renders/demon_girl/rig25d/frames/normalization_table.md`）：7 張 frame 高度 1700–1702px、top 199–200、bottom 1899–1901、左右留白 339–585px；同 3D guide 的 silhouette IoU 0.66–0.74（差異主要係 AI 重畫的翼／髮／法杖形狀，唔影響身高／腳底對位）。
- QA：`frames/sheet_frames_7dir.png`（7 張 2048² frame 註冊後總表）、`frames/sheet_frames_overlay_guide.png`（紅=3D guide、綠=frame 疊圖）。`aim_p24`／`aim_p48`／`aim_p72` 腳底同 guide 重疊良好；`aim_0` 因原畫比例較矮身，頭頂對齊後腳底同行但身型略闊。
- 對位流程已寫入 `tools/rig25d/normalize_finals.py`，`--picks view=path,...` 可臨時覆蓋 final 來源，`--refine` 可選做小範圍 IoU 微調（預設唔開，避免縮細）。

### 3.5 方向精簡：7 → 5（棄用 ±24）

原因：7 張 final 對照 3D guide 後發現 Qwen 重繪令 ±24 同 ±48 **視覺上係同一個角度**：

| 方向 | 3D guide | final 實際睇落 |
| --- | --- | --- |
| `m24`／`m48` | -24° 微轉／-48° 3/4 | 兩張都係左後 3/4＋左臉頰 hint（≈ -40°），肉眼幾乎分唔到 |
| `p24`／`p48` | +24° 微轉／+48° 3/4 | 兩張都係右後 3/4＋右臉頰 hint（≈ +40°） |
| `m72`／`p72` | 側面 72° | 側面、眼／臉清楚（≈ ±70°）✅ 明顯唔同 |
| `0` | 正背 | 正背 ✅ |

決策（用戶確認）：**只用 5 方向 — `aim_m72, aim_m48, aim_0, aim_p48, aim_p72`**（角度 -72 / -48 / 0 / +48 / +72）；±48 檔用 `aim_m48`＋`aim_p48`；保留 ±72。`aim_m24`、`aim_p24` 留喺 `restyle_final/` 歷史存檔，唔入 rig。證據圖：`docs/renders/demon_girl/rig25d/restyle/angle_evidence_m24_vs_m48.png`。

**5 方向狀態機規格（P2 rig 用）**
- 方向列表：`[-72, -48, 0, +48, +72]`（`aim_deg` 負 = 面向畫面左，沿用 3D template convention）。
- Bin 邊界（midpoint）：**-60, -24, +24, +60**；hysteresis **3°**（aim 越過 midpoint+1.5° 才轉去下一檔，回程要低過 midpoint−1.5°；避免抖動）。
- 殘餘角：0↔±48 最大 24°（midpoint 處）；±48↔±72 最大 12°。
- **Lean 補償**：sprite 固定後，|殘餘角| ≤ 12° 用上半身 lean（±12° 上限）補；即 aim=±24° 時顯示 0° sprite + lean ±12°，淨誤差 12°；aim=±30° 時轉 ±48° sprite + lean 反方向補。Lean 用短彈簧平滑過渡（~80–120ms）。
- 每個方向 view 由 `frames5/<view>.png`（2048²，manifest 骨錨點同一座標系）拆層＋建 `Skeleton2D`。

**5 方向 frames 已生成**（`normalize_finals.py` 預設 views 已改為 5 個；`--views all` 可重出 7 方向）：
- `build/rig25d/frames5/{aim_m72,aim_m48,aim_0,aim_p48,aim_p72}.png`（2048² RGBA）＋ `normalization.json`
- QA：`docs/renders/demon_girl/rig25d/frames5/sheet_frames_5dir.png`、`sheet_frames_overlay_guide_5dir.png`、`normalization_table.md`
- 5 張 frame 高度 **1700–1701px**、top y 200、bottom 1899–1900、左右留白 339–590px；與 3D guide IoU 0.66–0.70。
- 7 方向舊 frames 留在 `build/rig25d/frames/`、`docs/renders/demon_girl/rig25d/frames/` 作歷史。

### 3.6 道具統一（法杖）與大小平衡（2026-12-25）

**A. Canonical 法杖**
- 3D solo `Staff.png` 太簡單（淨係杖＋球）→ 以 3D solo Staff guide + `final_aim_0` 法杖頭 crop 做設計參考，Qwen 生成 `build/rig25d/canon/out/canon_staff_s3030.png`（s2024 有灰影殘影棄用）→ 去背 `canon/staff_master_rgba.png`：新月爪頭、粉紅 orb（白高光）、領口粉紅寶石、黑色杖身＋尖尾；orb r=56.5、杖尖 (348,995)、全長 ~841px。
- 直接全圖 Qwen edit（image1=frame, image2=staff_ref）**失敗**：佢會額外畫多支大法杖／scythe、角色姿勢漂移（`unify_test/test_m48_staff_s1414.png`）。
- 改用 **masked inpaint 移除舊杖 + 合成**：
  1. `unify_props.py staff-prep`：每方向用 orb blob 偵測＋舊杖軸線 corridor 做移除遮罩（`build/rig25d/unify/masks/<view>_staff_remove.png`）；`aim_m48` 舊杖係彎曲高杖，直線 corridor 遮唔晒（v1/v2 失敗），要由移除結果殘餘 hook 反向加遮罩（v3）先成功。
  2. Qwen `--mask` masked inpaint（prompt `remove_staff_inpaint.txt`，seed 1414，約 56–66s／張）：`aim_m72 / aim_m48(v3) / aim_0 / aim_p48 / aim_p72` 舊杖全部清走、背景純白、遮罩外只 0.02% 像素變；再自動清走小型殘餘點／淡色污漬 → `build/rig25d/unify/removed/<view>.png`。
  3. `unify_props.py staff-comp`：canonical 杖 warp 到每方向舊軸線（方向用舊 orb→tip 單位向量；**杖尖錨定喺舊杖尖位置**、orb = tip − u×target_len；target_len = 0.80 × 3D guide 杖長：m72 546.5、m48 550.9、aim_0 476.6、p48 466.4、p72 462.1 px）；還原握杖手指（原圖 skin 遮罩加返上杖前）。→ `build/rig25d/unify/staffed/<view>.png`。
  - 結果：5 方向法杖**同一設計**（新月爪＋粉紅 orb＋寶石＋尖尾），m48 都由「高舉長杖」變成同其他方向一樣貼地，比例一致。QA：`docs/renders/demon_girl/rig25d/unify/sheet_staff_unify_compare.png`（original／舊杖移除／canonical 合成 三排）。

**B. 大小平衡（5 方向角色大細一致）**
- 問題：Qwen 原始 final framing 差 17%（m72/m48 角色高 ~1010px；aim_0/p48/p72 ~860px），用 raw final 做對比圖會大細唔一。
- `normalize_finals.py` 已改為 **staffed 圖**做來源，並加 **size-balance**：
  - 偵測每方向 body landmarks：`horn_top`（頭部錨點附近最高點）、`sole`（腳部錨點附近最低暗點）、`head_w`（horn_top+0.28×body_h 行、頭部錨點所在 fg run 寬度）、`legs_cx`。
  - `rel_w = head_w / body_h`；`k = clip(sqrt(mean(rel_w)/rel_w), 0.97, 1.03)`（±3% 上限）；`s = tpl_h × k / body_h`；`ty = tpl_sole_y − s×sole`；`tx = tpl_legs_cx − s×legs_cx`（tpl_h=1701、tpl legs_cx、sole→1900）。
  - 注意：舊 `aim_m48` 量到 head_w 425 係因為量度行同法杖頭連埋一齊嘅假象；移除法杖後實測 head_w=384，所以 m48 其實唔係「大頭」，k 只需 0.992。
- 結果（新 `build/rig25d/frames5/`，來源 `unify/staffed`）：

| view | k | body height px | head width px | sole y | IoU vs guide |
| --- | --- | --- | --- | --- | --- |
| aim_m72 | 1.006 | 1712 | 632 | 1900 | 0.652 |
| aim_m48 | 0.992 | 1687 | 641 | 1900 | 0.725 |
| aim_0 | 0.992 | 1687 | 641 | 1900 | 0.696 |
| aim_p48 | 1.005 | 1710 | 632 | 1900 | 0.686 |
| aim_p72 | 1.006 | 1710 | 632 | 1900 | 0.656 |

- QA：`docs/renders/demon_girl/rig25d/frames5/sheet_frames_5dir.png`、`sheet_frames_overlay_guide_5dir.png`、`normalization_table.md`。5 張 body height 差 ≤1.5%、head width 差 ≤1.5%、腳底全部 y=1900。

**C. 翼統一（masked inpaint，已完成第一輪）**
- 全圖 Qwen edit 失敗（翼變巨翼＋角色漂移，棄用）。改用 masked inpaint：手工框每方向翼區做遮罩（`build/rig25d/unify/masks/<view>_wings_redraw.png`，遮罩只覆蓋翼區 foreground、排除 skin）→ Qwen masked inpaint（image1=無杖 frame、image2=`canon/wings_ref.png`、prompt `redraw_wings_inpaint.txt`、seed 1414）→ 只重畫遮罩內像素。
- 結果（`docs/renders/demon_girl/rig25d/unify/sheet_wings_inpaint_compare.png`，before/after 對照）：
  - 遮罩外改變：全部 ≤0.03%（角色其餘部分完全不動）。
  - 遮罩內改變：m48 37.3%、aim_0 26.3%、aim_p72 20.6%、aim_p48 16.1%、m72 0.1%（m72 遮罩命中率低／模型保守，基本無變）。
  - 效果：m48 由啞色棕翼變返深紫薄膜＋洋紅指骨邊（同 canonical 翼一致）；aim_0／p48／p72 邊緣／高光略統一；翼形狀同位置保持原本角度透視（冇硬貼 canonical 翼形）。
  - 限制（老實講）：m72 翼仍然偏淺粉紅、同其他方向深紫有少少分別；翼大小仍跟各方向原本構圖（aim_0／p48 較大、m48／p72 較細）— 呢個係角度透視差異，未做到「完全同一對翼」。
- 5 方向最終 1024 圖：`build/rig25d/unify/staffed_final/<view>.png`（無杖 frame + 翼 inpaint + canonical 法杖合成）；`docs/renders/demon_girl/rig25d/unify/final_<view>.png` 存檔。

**D. 最終 5 方向 frames（`build/rig25d/frames5/`，來源 `unify/staffed_final`）**
- body height 1687–1712px、head width 632–641px、sole y 全 1900；`docs/renders/demon_girl/rig25d/frames5/sheet_frames_5dir.png`（5 方向最終總表）、`sheet_frames_overlay_guide_5dir.png`、`normalization_table.md`。

### 3.7 P2a — Godot 原生 2.5D rig（`VesperRig25D`，2026-12-25）

- 檔案：`scripts/combat/rig25d/vesper_rig25d.gd`（`class_name VesperRig25D extends Node2D`）。
- 資產：`assets/characters/demon_girl/rig25d/frames/{aim_m72,aim_m48,aim_0,aim_p48,aim_p72}.png`（2048² RGBA，由 `tools/rig25d/build_rig25d_assets.py` 從 `frames5` 複製）＋ `rig25d_manifest.json`（view_order、key angles、bin boundaries、hysteresis、lean_max、anim names；每 view：texture、orb_center_px／orb_radius_px、feet_center_x_px、sole_y_px、content_top_y_px、body_height_px）。
  - 實測 orb frame 座標（2048 frame）：m72 (1467,983) r61.6、m48 (1386,948) r62.2、aim_0 (1572,994) r62.8、p48 (1563,1020) r61.9、p72 (1564,1042) r61.4；feet_cx 1011–1057。
- 每個 view（inner class `View25D`）：
  - `ViewPivot` 放喺 (256, 492)、frame sprite scale = 448 / body_height_px（約 0.262）→ 角色高 448px、腳底 y=492（同舊 v2 cutout constants 一致，player 的 Sprite3D pixel_size／offset 可直接沿用）。
  - 5 張 frame 對應 5 個 view；同一時間只顯示 active view（`visible` + `modulate.a` one-hot，無 ghosting）。
  - `orb_glow`：additive blend radial gradient Sprite2D，位置 = (orb − feet_center, −sole) × scale；直徑 ≈ orb 半徑 ×2.7；idle 脈動、run 快 pulse、cast 放大 + 加亮。
  - `flash_sprite`：同 texture 嘅 shader overlay（`COLOR = vec4(1,1,1, a*flash)`），hit 時 flash 由 0.82 線性衰減到 0（0.32s）。
  - lean：`set_aim_residual(deg)` 記 residual（±24 clamp）＋ `target_lean_deg = clamp(deg, ±12)`；`smooth_residual` 每幀 lerp（delta×12）；`pivot.rotation = smooth_residual × 0.55`（±6.6° 視覺 tilt）＋ idle/run tilt ＋ cast/hit tilt。
  - animations（procedural，唔使 AnimationPlayer）：`idle`（呼吸 bob 0–2.2px、微 sway 0.35°）、`run`（|sin| bounce 5.5px、sway 1.5px、tilt 0.6°）、`cast`（0.55s：orb_boost=sin(πt/d)、hop 6px、orb glow +115% scale、lean −2°）、`hit`（0.32s：flash 0.82→0、shake x ±6px、tilt ±3°）。
- 狀態機：`set_aim_deg(deg)` 同舊 v2 rig 一樣逐 bin 進退（boundaries [-60,-24,24,60]＋HYSTERESIS 3°：往右要 ≥ boundary+3、回程要 ≤ boundary−3）；轉 view 發 `view_changed(index, view_id)`；非 active views residual=0。
- API（方便日後 Player 整合）：`rig_ready`、`set_aim_deg`、`set_motion(moving, auto_run_ratio)`、`play_cast()`、`play_hit()`、`force_animation(name)`、`reset_state()`、`get_aim_deg()`、`get_active_index()`、`get_active_view_id()`、`get_active_view_node()`、`get_visible_view_ids()`、`get_current_weights()`、`get_animation_names()`、`get_view_count()`、`get_active_anim()`、`get_active_orb_local_position()`。
- **測試**：`godot --headless --path . --script res://tools/test_rig25d.gd` → **92 pass / 0 fail**（結構／view ids／tex 2048／orb anchor；exact bins；4 個 boundary × 滯後進出；one-hot weights；signal；lean clamp/smooth/rotation；anim run/cast/hit override 完結 & force_animation；orb glow boost/alpha；hit flash on/off；reset_state；orb 位置 per-view 不同）。
- **QA 渲染**：`godot --path . --resolution 1280x720 --script res://tools/qa_rig25d.gd -- <dir>`（注意要非 headless 先 render 到 SubViewport 圖像）→ 11 張 512² PNG：`docs/renders/demon_girl/rig25d/qa/`（01–05 idle 5 方向、06/07 lean、08 run、09 cast、10/11 hit）＋ 總表 `sheet_rig25d_qa.png`。視覺檢查：5 方向切換正常、orb glow 錨定正確、lean 有 tilting、cast orb 放大、hit 白閃光。
- **未做（下一步）**：
  - Player 整合／F6：`player.gd` 目前仍用舊 `DemonGirlCutoutRig` 做 F6 2D 備用（`test_cutout_2d.gd` 323 gate 依賴舊 rig 嘅 view ids／boundaries／mesh weights）。要轉用 `VesperRig25D` 做正式 2.5D default／F6，要同步改 Player visibility/hooks＋更新／拆分舊 cutout tests（`test_cutout_2d.gd`、`test_vesper3d.gd`）。
  - Skeleton2D skinned layers（Hair/Body/Dress/Wings/Sleeves/Staff 分層＋Polygon2D 權重＋Bone2D/IK/Jiggle）— 需先做逐層分層；現時 P2a 係單圖 procedural rig（無 bone skinning）。

### 3.8 P2b — Rigby2D 導入（5 方向 rig + Godot wrapper + Web flipbook 完成，2026-12-25）

- **Runtime 驗證**：Rigby2D 0.6.2（portable exe / Godot addon / demo，SHA256 對過 release）；addon 放 `addons/rigby2d/`（`rigby_godot.dll` + `rigby2d.gdextension`）；Godot 4.8-stable 實測 load + render 正常。
- **CLI**：clone rigby2d source 到 temp（node 24/npm install）；`node bin/rigby.js` 可用 `convert / run (Pyodide Python API) / export / pose`。
- **5 方向分層**（`tools/rigby25d/split_layers.py`）：`build/rigby25d/<view>/layers/` 8 層 — `wing_l, wing_r, leg_l, leg_r, body, hair, horns, staff`。自動化：canonical staff warp 精確 mask；horns = 紫色 seed 自動偵測；wings = hue>=157 seed + per-view wing boxes；hair = 低飽和暗色＋頭頂高光 connected comps＋側髮束；legs = 由 manifest 腳錨點推出嘅底部 band ∩ 非裙色；body = 其餘。**已知瑕疵**：層邊界有重複 outline／小缺口（m72/p48/p72 頭髮有少量 pink 漏格、wings 邊界粗糙、部分髮絲跌入 body）——pilot 可用，量產前要 underlap inpainting／edge feather。
- **Rigby skeleton**（`tools/rigby25d/build_rigby_rig.py --views all`）：每方向裁切層 alpha bbox → pack atlas（2048×2048 或 2048×1024）→ skeleton JSON 4.3 → `rigby convert` → `build/rigby25d/<view>/skeleton/<view>.rigby`。**9 骨**：root / torso / head / hair / wing_l / wing_r / leg_l / leg_r / staff（pivot 自動由 landmark 計：waist=top+0.63H、head=0.43H、hair=0.09H、legs=0.72H 於 foot 錨點 x、wing root = 翼層內側 12% band 重心、staff = 手部 skin 重心）；8 slots（back→front: wing_l, wing_r, leg_l, leg_r, body, hair, horns, staff），全部 rotation 0 純平移 hierarchy，image attachments 相對骨位置。
- **動畫**（`tools/rigby25d/anim_vesper25d.py`，`rigby run` 執行；5 方向共用）：`idle` 2.0s loop（root bob y 0→2.5、torso/head sway、hair ±2.2°、wings 拍 ±3°/−2.2°、staff ±1.2°）；`run` 0.6s loop（root 雙彈跳 0→7px + x sway ±1.5、leg_l/leg_r 交替 ±9°/−8°、torso ±2.4°、hair 拖尾 ±3.8°、wings 拍 ±5°、staff ±2.6°/bob）；`cast` 0.6s one-shot（torso −3.5°→+4°、root +4px hop、staff rotate +7→−6° + translate (−2,10)→(8,20)→0、hair/wings/head 跟隨）；`hit` 0.35s one-shot（root x 震 7→−4→2→0、torso +6→−3.5→1.5→0、head −5→3、hair +6→−4、wings 張 ±8°、staff −5→2）。Export → `assets/characters/demon_girl/rigby25d/<view>/{view}.skel/.atlas/.png`（5 方向）。
- **Godot wrapper** `scripts/combat/rigby25d/vesper_rigby25d.gd`（`class_name VesperRigby25D`）：5 個 `RigbySkeleton2D`（ClassDB.instantiate）＋ manifest（`tools/rigby25d/build_rigby25d_assets.py` → `assets/characters/demon_girl/rigby25d/rigby25d_manifest.json`：feet_cx、sole_y、body_h、orb_center、orb_radius、staff_grip）；單一可見 view；**方向狀態機**（-60/-24/+24/+60、3° hysteresis、view_changed signal、one-hot weights）；**lean**（residual ±24→目視 ±12×0.55 繞腳中心 rotate view node）；orb glow additive sprite 錨定每 view orb；cast 期間 orb boost、hit 期間暖色 modulate 閃光；API 同 VesperRig25D 一致（`rig_ready, set_aim_deg, set_motion, play_cast, play_hit, force_animation, reset_state, get_*`；`play_cast/play_hit` 用 override timer＋ `RigbySkeleton2D.play(name, loop, mix)`）。
- **測試**：
  - `tools/test_rigby25d.gd`（headless）→ **103 pass / 0 fail**（addon 註冊、5 個 RigbySkeleton2D、9 骨、4 clips、orb 錨點、5 bins + 4 個 boundary 滯後進出、weights、signal、lean clamp/smooth/rotation、run/idle 切換、cast/hit override 完結、orb boost、hit tint、reset、per-view orb 位置）。
  - `tools/qa_rigby25d.gd`（windowed 512² SubViewport 截圖）→ 11 張：`docs/renders/demon_girl/rig25d/rigby_qa/`（5 idle dirs、lean、run×2、cast×2、hit）＋ `sheet_rigby25d_qa.png`。
- **Web bake flipbook**（用戶選「由 Rigby2D 動畫 bake frames」）：
  - `tools/bake_rigby25d_frames.gd`（windowed）：每方向 × 4 clip 逐幀 `advance(t)` 截 512² PNG → `build/rigby25d/bake_frames/`（180 幀：idle 10、run 10、cast 10、hit 6 × 5 dirs；idle 5fps loop、run/cast 16.7fps、hit 17.1fps）。
  - `tools/rigby25d/pack_web_frames.py`：縮到 256² tile，pack 成 **3 張 2048² sheet**（3.0/3.2/2.7 MB，合共 **8.65 MB**）→ `assets/characters/demon_girl/rigby25d/web/{sheet_0..2.png, web_frames.json, web25d_manifest.json}`。
  - `scripts/combat/rigby25d/vesper_web25d.gd`（`class_name VesperWeb25D`，純 GDScript）：同一 API／狀態機／lean／orb glow／cast boost／hit tint，用 `Sprite2D` region 播 tile frames；**測試** `tools/test_web25d.gd` → **53 pass / 0 fail**；QA `tools/qa_web25d.gd` → `docs/renders/demon_girl/rig25d/web_qa/sheet_web25d_qa.png`（11 張，同 Rigby QA 一致）。
- **分層瑕疵修復（2026-12-25）**：新增 `tools/rigby25d/refine_layers.py`（`--views all`）：
  - **Hair cleanup**：`binary_fill_holes` 修補被 `body` 食咗嘅頭髮洞（m72 4,266px、aim_0 2,280px、m48 727、p72 297、p48 133）＋ 4 輪相鄰 hair-coloured 散髮絲由 `body` 拉返 `hair`（113–332px／view）。
  - **Underlap 補底**：每個 back 圖層向前面圖層（front layers）方向長出 band — wings 18px、legs 46px、body 26px、hair 14px（限制只喺 front layer 遮擋區內），並用 **3×3 鄰居顏色平均逐步向外傳播**填色（唔用 cv2.inpaint，避免大 mask 出現白色 ghost）。Underlap px：body 46–73k、hair 1.8–9.6k、legs 11–31k、wings 3–34k；**rest-pose composite 同原圖 0.00% 差異**。
  - 效果（`rigby_qa`／`web_qa` 新 sheet 對比）：cast 舉杖／run 擺腿／hair sway 時唔再露白洞或白色 ghost；staff 後面見到裙色延續、裙下見到襪色延續、牛角後面頭髮補齊。剩餘小瑕疵：層邊界仍有少少原圖 outline 重複（微細深色線），m72 翼色未統一。
  - 重建：`build_rigby_rig.py` 改用 `layers_refined`（pivot 仍用 raw masks）；重跑 5 方向 rig → anim → export → assets；重 bake 180 幀 → pack（3 sheets **8.38 MB**）；`test_rigby25d` 103/0、`test_web25d` 53/0、`test_player_rig25d` 58/0、`test_rig25d` 92/0。
- **Player 整合（已完成，feature flag 控制）**：`scripts/combat/player.gd` 加 `rig25d_enabled`（預設 `false`，保持舊 gates／行為不變）＋ lazy `_build_rig25d_visual()`（512² SubViewport `Rig25DViewport` + billboard `Rig25DSprite3D`，pixel_size/offset 沿用 CUTOUT 常數；桌面用 `VesperRigby25D`、`OS.has_feature("web")` 用 `VesperWeb25D`）；`set_rig25d_enabled(bool, enter_2d=true)`、`is_rig25d_enabled()`、`get_rig25d_rig()/get_rig25d_sprite()/get_rig25d_viewport()`；`_apply_cutout_visibility()` 3-way（3D / legacy cutout / rig25d）；`_update_cutout_visual()` 餵 aim/motion 去 rig25d；`cast_nova()`→`play_cast()`、`apply_damage()`→`play_hit()`、reset/`toggle_cutout_mode()`（F6）都會 reset／route rig25d。**測試 `tools/test_player_rig25d.gd` → 54 pass / 0 fail**；舊 gates 全部照過：`test_cutout_2d` 323/0、`test_vesper3d` 243/0、`test_vesper_facing` 114/0、`test_rig25d` 92/0、`test_rigby25d` 103/0、`test_web25d` 53/0。
  - 註：因為舊 tests（323+243）仍斷言「預設 3D、F6 legacy v2 cutout」，所以 `rig25d_enabled` 暫時預設 false；要正式做 default 2.5D，下一步要更新／拆分舊 tests 再 flip 預設值（或加新 debug action）。
- **玩家預設已 flip（2026-12-25）**：`rig25d_enabled = true`、`cutout_2d_enabled = true` → **VESPER 預設＝2.5D Rigby2D rig**（桌面 `VesperRigby25D` / Web `VesperWeb25D`）；`_ready` 時 `_build_rig25d_visual()` 建好；**F6 toggle → 新真 3D GLB**，再按返 2.5D。舊 v2 cutout 保留作 `set_rig25d_enabled(false)` fallback。舊 gates `test_vesper3d.gd`／`test_cutout_2d.gd` 開頭已加 `_player.set_rig25d_enabled(false)` 強制舊 semantics（243/0、323/0 繼續過）；`test_player_rig25d.gd` 更新為預設 2.5D（**58 pass / 0 fail**）。其他 gates：`test_vesper_facing` 114/0、`test_phase1..5` 46/166/137/130/219、`test_arena_bounds` 30/0、`test_web_joystick` 82/0、`test_combat_hud_layout` 46/0、`test_enemy_no_knockback` 22/0、`test_speed_controls` 60/0、`test_stage_director` 130/0、`test_telephoto_camera` 12/0、`input_melee_test` exit 0；實機 QA 截圖 `docs/renders/demon_girl/rig25d/rigby_qa/player_default_combat.png`（combat scene 預設顯示 rig25d + orb glow）。
- **待做**：Web export 實測（PCK 大細／addon DLL exclude）；m72 翼色；atlas／perf 收尾（分層 underlap 已完成；剩餘微細 outline 重複）。

## 4. 下一步（P2 剩餘）

1. **Player 整合（2.5D default／F6 ↔ 3D）**：將 `VesperRig25D` 放入 Player 嘅 512² SubViewport（取代／並存舊 CutoutRig），`_update_*_visual` 餵 aim/motion、cast/hit hooks 接線；處理舊 `test_cutout_2d.gd`（323）／`test_vesper3d.gd`（243）相容或更新 gate。
2. **逐層分層＋Skeleton2D skinning**：把 5 方向 frames 拆層（Hair 前／後、Dress、Sleeves、Wings、Legs、Boots、Staff＋orb、Face）→ `Polygon2D` internal mesh＋`add_bone(path, weights)`＋`Skeleton2D`/`Bone2D`/IK/Jiggle（Godot 原生）。現有 3D solo passes 可做遮擋位引導。
3. **RealESRGAN 放大（可選）**：本地 ComfyUI `upscale_models/` 目前係空（得 placeholder）；要下載 RealESRGAN_x4plus_anime_6B 或直接用現有 2048 frames。
4. **翼 m72 色調微調（可選）**：m72 翼仍偏粉紅。
5. 5 方向 atlas 出 Desktop 2048²／Web 1024²、`test_rig25d.gd` 擴充、QA 截圖、perf、Web export、文件。

1. **放大**：把 `build/rig25d/frames5/*.png`（2048²，1024 有效解像度放大 1.9–2.0×）用 RealESRGAN anime 6B 放大質素，或直接用 1024² frames 做 atlas（視乎 Desktop／Web 尺寸）。`aim_0` 來自原畫 667×1000，有效解像度約 1020px 高，同其他方向相若。
2. **逐層分層／atlas（5 方向）**：由 5 張 frame 或對應 3D solo pass 切出最終圖層（Hair 前／後、Dress 裙片、Wings、Sleeves、Staff＋orb、Legs、Boots、Face）；Qwen 逐層重繪已證可保留遮住位完整，但要加 silhouette 鎖／以 `crop.json` 對位貼返 frame。5 方向比 7 方向少 29% 圖層量。
3. **Godot 原生 Skeleton2D**：由 `build/rig25d/templates/manifest.json` 自動生成 5 個方向 view（Skeleton2D＋Bone2D 骨＋Polygon2D mesh 權重）＋ 5-bin 方向狀態機（-60/-24/+24/+60、3° hysteresis）＋上半身 lean ±12°＋短過渡；`SubViewport → Sprite3D` 沿用。
4. 出 2048² Desktop atlas／1024² Web atlas；`test_rig25d.gd`（5 方向邊界／滯後測試）、QA 截圖、perf、Web export、文件。
