# Demon Girl 3D Rebuild — Phase 0 商業授權審核（2026-12-24）

> 目的：確認「真 3D、商業發佈、同時出 Desktop + Web」路線下，邊啲工具／權重可以用嚟生成或製作最終遊戲資產。
> 結論先行：**最終 3D 資產（mesh、UV、貼圖、骨架、動畫、shader）全部由本地原創 Blender／GDScript pipeline 製作，唔會包含任何 AI image-to-3D 生成嘅 mesh 或貼圖。** 本地 AI 3D 今次只列作「未採用／內部評估」；參考圖只作視覺設計依據。

## 1. 本地 ComfyUI 3D 能力盤點（2026-12-24 實查）

| 項目 | 實查結果 | 可否用於最終商業資產 |
| --- | --- | --- |
| Hunyuan3D 2.0 DiT 權重 | `D:\Comfy-Desktop\ComfyUI-Shared\models\diffusion_models\hunyuan3d-dit-v2-0-fp16.safetensors`（4.59 GB，唯一 Hunyuan3D 權重） | ❌ 未採用（見下） |
| Hunyuan3D shape VAE / paint / refiner 權重 | 本地 `models/` 內未發現 | ❌ 不完整，無法直接跑完整 shape+texture pipeline |
| ComfyUI 內建 3D 節點 | 有 `Hy3DModelLoader`、`Hy3DVAELoader`、`Hy3DGenerateMesh`、`Hy3DPaint*`、`Trellis2*`、`Tripo*`、`Rodin3D*` 等節點定義（ComfyUI 0.50.0） | 節點只係工具；用嚟叫收費 API 嘅節點（Tencent/Tripo/Rodin）唔符合「免費 + 最終商業」要求 |
| TRELLIS / TRELLIS 2 權重 | 本地無 | ❌ 未安裝；唔在今次 Phase 0–6 範圍 |
| ComfyUI 依賴（Qwen Edit 2511 等） | 已安裝，用作 v1／參考圖生成；唔會輸出最終 3D 資產 | 只作內部參考工具 |

## 2. 授權條款重點（已核對官方 LICENSE 原文）

### Tencent Hunyuan 3D 2.0 Community License（release 2025-01-21）
- **Territory 限制**：全球 **不包括歐盟、英國、南韓**；協議明文「THIS LICENSE AGREEMENT DOES NOT APPLY IN THE EUROPEAN UNION, UNITED KINGDOM AND SOUTH KOREA」。
- **規模門檻**：若 Licensee 所有產品／服務每月活躍用戶 > 100 萬（release date 起計前一個月），必須另行向 Tencent 申請授權。
- **分發條件**：向第三方分發 Hunyuan3D Works 時須附上完整協議、修改聲明、"Powered by Tencent Hunyuan" 標示及指定 Notice 文本；不得在 Territory 外使用。
- **輸出**：Tencent 對 Outputs 不主張權利（第 6(d) 條），但使用 Outputs 仍受 Territory／規模／分發條件約束。
- **判斷**：對「全球商業發佈（含歐美／Web）」而言帶地域及合規負擔，而且本地只有 DiT、缺 shape VAE／paint 權重；**唔採用於最終資產**。

### Microsoft TRELLIS
- GitHub repo LICENSE 為 **MIT License**（Copyright (c) Microsoft Corporation），可商用、可修改、需保留版權聲明。
- 但本地未安裝任何 TRELLIS / TRELLIS 2 權重；若日後要評估，仍要逐個核對其依賴模型（DINOv3、text encoder、VAE 等）嘅 weights 授權。
- **判斷**：今次未採用（無權重 → 唔花時間下載）；保留作日後替代方案。

### 其他工具／素材
| 元件 | 授權 | 狀態 |
| --- | --- | --- |
| Blender 5.3.1（建模／綁骨／動畫／glTF 匯出） | GPL-3.0-or-later（工具）；用佢產生嘅輸出不受 GPL 約束 | ✅ 用於最終資產製作 |
| Godot 4.8（Milestone／GL Compatibility） | MIT | ✅ runtime |
| 自寫 glTF 導出（Blender 內建 `export_scene.gltf`） | Blender 內建 | ✅ |
| 自寫 cel shader／GDScript | 本專案原創 | ✅ |
| 自寫 Blender Python 生成器 `tools/blender/vesper3d/` | 本專案原創 | ✅ |
| 參考圖（用戶提供 Nano Banana 3 六格 sheet 兩張） | 用戶生成／提供；平台條款由用戶確認 | ✅ 只作視覺設計參考，唔入 build |
| Real-ESRGAN anime 6B（v1/v2 2D 用） | BSD-3-Clause | 歷史用途；3D 流程未用 |
| 外部 HDRI／texture／字體／動作庫 | 無 | 全部程序生成或原創 |

## 3. 決策

1. **Phase 0 結論**：走「**純 Blender 原創拆件建模 → 自寫權重／骨架／動畫 → GLB → Godot 真 3D cel shader**」路線；符合「最高質量、商業可發佈、免費、Desktop + Web」。
2. **Hunyuan3D 2.0**：不作最終 mesh／貼圖來源；本地已下載嘅 DiT 權重不會進 build，亦不會被任何 build script 引用。
3. **TRELLIS 2**：本次不下載；如日後要用，先另做一輪 weights 授權審核。
4. **參考圖**：`docs/reference/demon_girl_turnaround_sheet.png`（v2 2D 用）及 `docs/reference/demon_girl_turnaround_3d_ref.png`（用戶 2026-12-24 再上傳嘅第二張六格 sheet）只作設計／比例／顏色依據；遊戲 build 唔包原圖。
5. 所有最終 3D 資產可追溯：由 `tools/blender/vesper3d/build.py` 由零生成，無外部 mesh／texture 依賴。

> 以上為技術／授權事實整理，非法律意見；正式發佈前建議由負責人覆核。
