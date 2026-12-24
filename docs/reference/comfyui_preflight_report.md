# ComfyUI 預檢 / 阻塞報告 — Demon Girl 2D Cutout Directions

日期：2026-12-24
狀態：**歷史預檢文件（2026-12-24）。四個指定模型已下載並通過 SHA-256 校驗（30.36 GB）。後續 Phase A–F 已完成：Phase B 方向生成／評分／選圖、Phase C 2× 放大＋BiRefNet 去背、Phase D 拆件、Phase E–F Godot 2D 拆骨＋SubViewport→Sprite3D＋F6 切換；完整結果見 `docs/reference/demon_girl_2d_report.md`。未 commit。**

## 1. 環境

- ComfyUI Desktop 已安裝；更新後已於 2026-12-24 20:00 重新啟動 ComfyUI API server，現正運行於 `http://127.0.0.1:8188`（ComfyUI `0.50.0`、Python `3.13.12`、PyTorch `2.12.1+cu130`，實際 listener PID 9892）：
  - Install：`D:\Comfy-Desktop\ComfyUI-Installs\ComfyUI\ComfyUI`
  - Shared models：`D:\Comfy-Desktop\ComfyUI-Shared\models`
  - Python / torch：standalone-env，PyTorch `2.12.1+cu130`，ComfyUI `v0.49.3`
  - GPU：NVIDIA GeForce RTX 5090 D（32 GB VRAM）
- OpenCode 目前只配置了 `blender-mcp`，**沒有 ComfyUI MCP**；會用 ComfyUI HTTP API（`/prompt`、`/history`、`/view`）提交 workflow；之後要用 ComfyUI 時會自動先啟動 API server，無需手動開。
- Shell PATH 冇 blender / comfy；Blender 5.3.1 在 `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`（與本任務無關，之前 3D 實驗檔案未接入遊戲）。

## 2. 指定模型檔案檢查（已下載並校驗）

初次預檢時四個檔案全部缺失，已按指示停低報告；2026-12-24 依用戶要求下載到以下位置，全部檔案大小與 Hugging Face LFS SHA-256 吻合，無殘留 `.part` / chunk 檔：

| 指定檔案 | 實際位置 | 大小（bytes） | 狀態 |
| --- | --- | --- | --- |
| `qwen_image_edit_2511_fp8_e4m3fn.safetensors` | `D:\Comfy-Desktop\ComfyUI-Shared\models\diffusion_models\` | 20,430,635,216 | **已下載・大小 + SHA-256 通過**（`0e5d929c…e05e391a5`） |
| `qwen_2.5_vl_7b_fp8_scaled.safetensors` | `D:\Comfy-Desktop\ComfyUI-Shared\models\text_encoders\` | 9,384,670,680 | **已下載・大小 + SHA-256 通過**（`cb5636d8…959c5c0b4`） |
| `qwen_image_vae.safetensors` | `D:\Comfy-Desktop\ComfyUI-Shared\models\vae\` | 253,806,246 | **已下載・大小 + SHA-256 通過**（`a70580f0…23e023d1f`） |
| `qwen-image-edit-2511-multiple-angles-lora.safetensors` | `D:\Comfy-Desktop\ComfyUI-Shared\models\loras\` | 295,140,688 | **已下載・大小 + SHA-256 通過**（`42426ded…5bb6765`） |

下載記錄：4 檔分段並行下載（64 MiB chunks，16 workers），合共 30,364,252,830 bytes（30.36 GB），耗時 933.8 秒；完整 SHA-256 如下：
- 主模型：`0e5d929c7e7a970170e1655b058d7c28961c4b86c847367a9499e94605e391a5`
- Text encoder：`cb5636d852a0ea6a9075ab1bef496c0db7aef13c02350571e388aea959c5c0b4`
- VAE：`a70580f0213e67967ee9c95f05bb400e8fb08307e017a924bf3441223e023d1f`
- Multi-angle LoRA：`42426ded4e25fd22879d9e198b857556445ef4ca56e8da3246d0345155bb6765`

> 初次預檢時未用任何近似模型代替（現有 `qwen_image_edit_2509_int8_convrot.safetensors` 舊版 2509 INT8、SDXL、Illustrious、Hassaku 均非指定模型）；下載完成後 Phase B 會使用以上四個指定檔案。

### 下載來源（HF 檔案清單已核對）
- 主模型（20.4 GB）：`https://huggingface.co/drbaph/Qwen-Image-Edit-2511-FP8/resolve/main/qwen_image_edit_2511_fp8_e4m3fn.safetensors`
  → `D:\Comfy-Desktop\ComfyUI-Shared\models\diffusion_models\qwen_image_edit_2511_fp8_e4m3fn.safetensors`
- 文字編碼器：`https://huggingface.co/Comfy-Org/Qwen-Image_ComfyUI/resolve/main/split_files/text_encoders/qwen_2.5_vl_7b_fp8_scaled.safetensors`
  → `D:\Comfy-Desktop\ComfyUI-Shared\models\text_encoders\qwen_2.5_vl_7b_fp8_scaled.safetensors`
- VAE：`https://huggingface.co/Comfy-Org/Qwen-Image_ComfyUI/resolve/main/split_files/vae/qwen_image_vae.safetensors`
  → `D:\Comfy-Desktop\ComfyUI-Shared\models\vae\qwen_image_vae.safetensors`
- 多角度 LoRA（295 MB）：`https://huggingface.co/fal/Qwen-Image-Edit-2511-Multiple-Angles-LoRA/resolve/main/qwen-image-edit-2511-multiple-angles-lora.safetensors`
  → `D:\Comfy-Desktop\ComfyUI-Shared\models\loras\qwen-image-edit-2511-multiple-angles-lora.safetensors`

## 3. 節點檢查

| 項目 | 實際 API 驗證結果（2026-12-24 20:00 更新後重啟，`/object_info` 共 1,422 nodes） |
| --- | --- |
| Qwen Image Edit / Plus 節點 | core `comfy_extras/nodes_qwen.py` 的 `TextEncodeQwenImageEdit`、**`TextEncodeQwenImageEditPlus`** 已載入；`/models/diffusion_models`、`/models/text_encoders`、`/models/vae`、`/models/loras` 都見到今次下載嘅四個指定檔案 |
| 去背（BiRefNet / rembg） | `comfyui-rmbg` 已載入（v3.6.1，50 nodes）：`BiRefNetRMBG`、`RMBG`、`AILab_BiRefNetV2`、`AILab_RMBG3`、`AILab_VRMBG` 等可選；`models\background_removal` 仍**冇權重檔**，首次執行可能要另行下載／補權重（未執行驗證） |
| 分割 | `SAM2Segment`、`SAM3_Detect`、`SAM3_TrackPreview` 等節點有註冊；**找不到 GroundingDINO 節點**；SAM 權重未確認／`models\detection` 為空 |
| 放大模型 | `UpscaleModelLoader`、`ImageUpscaleWithModel` 節點存在；但 `upscale_models` / `latent_upscale_models` 目錄仍為空，暫時冇動漫放大模型權重（如 Phase C 需要，要另行提供） |
| ComfyUI API | **已啟動並運作**：`GET http://127.0.0.1:8188/system_stats` → HTTP 200；四個指定模型都出現在 `/models/{folder}` 清單 |

## 4. 模型授權檢查（Hugging Face API / model card metadata）

| 模型 | 授權 | 商業遊戲使用 |
| --- | --- | --- |
| `Qwen/Qwen-Image-Edit-2511`（主模型上游） | Apache-2.0 | 允許（需遵守 Apache-2.0 條款，保留授權聲明） |
| `drbaph/Qwen-Image-Edit-2511-FP8`（實際 fp8 檔案來源 repo） | Apache-2.0 | 允許（同樣需遵守 Apache-2.0；未核對第三方量化者額外條款以外的商標 / 專利條款） |
| `Qwen/Qwen2.5-VL-7B-Instruct`（文字編碼器上游） | Apache-2.0 | 允許 |
| `Comfy-Org/Qwen-Image_ComfyUI`（VAE / text encoder repack） | Apache-2.0 | 允許 |
| `fal/Qwen-Image-Edit-2511-Multiple-Angles-LoRA` | Apache-2.0 | 允許 |
| `comfyui-rmbg` / BiRefNet（未下載權重） | 原始碼註解列 BiRefNet models Apache-2.0 | 未下載 / 未核對實際權重檔；如使用需再次確認 |

> 以上只係根據 Hugging Face metadata / repo 標示，唔構成法律意見；正式發行前請保留 LICENSE 文件並自行覆核最終模型條款。

## 5. Phase A 已完成（參考圖準備，未覆寫原圖）

- 原圖：`docs/reference/demon_girl_back.png`（由對話上傳 JPEG 無損轉存 PNG，2000×1125；未改動原圖 / 資料庫內原檔）
- 無損緊裁：`docs/reference/demon_girl_back_crop.png`（bbox 638×1023，完整角色 + 法杖）
- Qwen Edit 白底輸入圖：`docs/reference/demon_girl_back_white.png`
  - 1024×1536、純白 `#FFFFFF` 底、LANCZOS 放大、角色 + 法杖完整、內容高度 1306 px = 85.0% 畫布高度、水平置中
  - 已複製一份：`assets/characters/demon_girl/reference/demon_girl_back_edit_input.png`
- `aim_0`：按指示保留原圖正後方方向，唔重新生成（Phase B 揀圖時會用返 `demon_girl_back_white.png` 作 aim_0 來源）。

## 6. Phase B 預定設定（未執行）

- 模型：`qwen_image_edit_2511_fp8_e4m3fn.safetensors` + `qwen_2.5_vl_7b_fp8_scaled.safetensors` + `qwen_image_vae.safetensors` + `qwen-image-edit-2511-multiple-angles-lora.safetensors`
- 設定：1024×1536、Steps 32、CFG 4.0、Euler + Simple、LoRA 0.85（可試 0.8–0.9）、每方向 4 個不同 seed；不用 Lightning / 4-step 蒸餾 / GGUF / SDXL / Illustrious / Hassaku
- 方向與 prompt prefix：
  - `aim_-65`：`<sks> back-left quarter view elevated shot full body`
  - `aim_-35`：`<sks> back-left quarter view elevated shot full body`（較接近背面、面向左前上）
  - `aim_0`：原圖（不生成）
  - `aim_+35`：`<sks> back-right quarter view elevated shot full body`（較接近背面、面向右前上）
  - `aim_+65`：`<sks> back-right quarter view elevated shot full body`
  - `front`：`<sks> front view elevated shot full body`
  - 每個方向後接你指定的保留指令（exact same chibi demon girl...），並以原圖作單一參考；生成 front 後左右方向可加 front 作雙參考。
- 輸出目錄：`assets/characters/demon_girl/directions/candidates/<direction>/cand_*.png`、揀中圖 `directions/aim_-65.png` 等、contact sheet `directions/contact_sheet.png`
- Workflow 記錄預定：`tools/comfyui/workflows/demon_girl_directions.json`（待模型到齊、API 驗證節點後才實際生成及保存，現時未建立，避免未經驗證的 workflow JSON）。

## 7. 未完成 / 下一步

- [x] 已將 4 個指定模型檔放入 `D:\Comfy-Desktop\ComfyUI-Shared\models\...` 對應資料夾；大小 + SHA-256 全部通過（30.36 GB，30,364,252,830 bytes）。
- [x] ComfyUI API server 已啟動（`http://127.0.0.1:8188`，HTTP 200），四個指定模型經 `/models/{folder}` 確認可見。
- [ ] 建立並驗證 workflow，跑 Phase B（6 方向 × 4 候選 + 評分 + contact sheet）。
- [ ] 如方向一致性唔合格，會按指示停喺 Phase B 報告，唔夾硬入 Phase C。
- [ ] Phase C–F（風格檢查 / 2x 放大 / 去背 / 拆件 / Godot Skeleton2D 拆骨 / SubViewport + Sprite3D + F6 切換 2D/3D + 遊戲截圖驗收）全部**未開始**。
- 遊戲現有 3D Vesper 視覺與 gameplay 未改動；未建立 F6 或任何 2D 資產；未 commit。
