# Monster Redesign — Phase E Candidate Sheets

狀態：本地 ComfyUI 生成中／已完成後更新。**候選圖未寫入遊戲、未覆蓋舊素材。**

## 流程

1. `tools/comfyui/build_monster_guides.py`：用 Python/PIL 畫出每隻怪物嘅構圖 guide（底座 footprint、比例、武器／頭／表情位置）。Guide 只作 layout 控制，唔係遊戲美術。
2. `tools/comfyui/run_monster_candidates.py`：本機 ComfyUI（`http://127.0.0.1:8188`），Qwen Image Edit 2511 FP8 + Multiple-Angles LoRA，12 steps、CFG 4.0、euler/simple；每隻 4 個 seed。
   - S / M：1024×1024 直接生成。
   - L / XL：1152×768 生成 → RealESRGAN_x4plus_anime_6B ×4 → Lanczos 1536×1024。
   - MINIBOSS / BOSS：1152×864 生成 → RealESRGAN_x4plus_anime_6B ×4 → Lanczos 2048×1536。
   - 白底 → 透明（flood fill + guide mask + 封閉白洞清理）→ 內容闊最多 85%、底部對齊基線、pivot 置中。
3. `tools/comfyui/make_monster_contact_sheets.py`：每隻怪物 2×2 contact sheet，底色棋盤格代表透明。

## 檔案位置

- Guides：`docs/renders/monster_redesign/guides/guide_{id}.png`
- 白底原圖：`docs/renders/monster_redesign/raw/{id}/monster_{id}_{class}_cand{1..4}_raw.png`
- 透明候選 PNG：`assets/monsters/candidates/{id}/monster_{id}_{class}_cand{1..4}.png`
- 逐隻 contact sheet：`docs/renders/monster_redesign/candidates/contact_{id}.png`
- 驗證／seed manifest：`docs/renders/monster_redesign/candidates/candidates_validation.json`、`docs/renders/monster_redesign/candidates_manifest.json`

## 揀圖方式

逐隻睇 `contact_{id}.png`，回覆例如：

```
mireling 2、skitter 3、sporeling 1、brute 2、thorncast 4、gloamjelly 3、motejelly 1、sporevent 2、bog_tyrant 1、thorn_oracle 3、gravemaw 2
```

未選定前唔會做 Phase F（Godot sprite rig／footprint 碰撞／格仔生成／HP class／精英 overlay）。
