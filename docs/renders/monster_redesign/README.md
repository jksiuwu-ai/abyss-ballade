# Monster Redesign — Phase E 最終素材與 Phase F QA

狀態（2026-12-25）：**Phase A 規格、Phase E 44 張候選、最終 11 張透明 sprite、Phase F Godot 整合及 QA 已完成。** 未 commit／push／deploy；玩家 VESPER、UI 面板位置、`ui_layout_baseline.json`、Stage 數值／掉落表沒有改。

## 最終揀圖（`final/final_picks.json`）

Phase E 原本等用戶逐隻揀圖；因只回覆 `start`，Phase F 暫用「最適合 85% 闊 fit」的推薦選擇：

| 怪物 | 等級 | 揀選 | 最終檔案（`assets/monsters/`） | 畫布 |
|---|---|---|---|---|
| mireling | M | 4 | `monster_mireling_M.png` | 1024×1024 |
| skitter | S | 1 | `monster_skitter_S.png` | 1024×1024 |
| sporeling | S | 4 | `monster_sporeling_S.png` | 1024×1024 |
| brute | L | 2 | `monster_brute_L.png` | 1536×1024 |
| thorncast | M | 2 | `monster_thorncast_M.png` | 1024×1024 |
| gloamjelly | L | 1 | `monster_gloamjelly_L.png` | 1536×1024 |
| motejelly | S | 1 | `monster_motejelly_S.png` | 1024×1024 |
| sporevent | XL | 1 | `monster_sporevent_XL.png` | 1536×1024 |
| bog_tyrant | MINIBOSS | 1 | `monster_bog_tyrant_MINIBOSS.png` | 2048×1536 |
| thorn_oracle | MINIBOSS | 1 | `monster_thorn_oracle_MINIBOSS.png` | 2048×1536 |
| gravemaw | BOSS | 1 | `monster_gravemaw_BOSS.png` | 2048×1536 |

全部最終 sprite：RGBA 透明底、alpha content 闊 = 畫布 85%、content 底部基線 = 畫布底留 3%、pivot 在底座中心。GRAVEMAW 垂直壓扁最多（約 11%）。

## 生成與 normalize 流程

1. `tools/comfyui/build_monster_guides.py`：用 Python/PIL 畫每隻怪物構圖 guide（底座 footprint、比例、位置）；只作 layout 控制，不是遊戲美術。
2. `tools/comfyui/run_monster_candidates.py`：本機 ComfyUI（`http://127.0.0.1:8188`），Qwen Image Edit 2511 FP8 + Multiple-Angles LoRA，12 steps、CFG 4.0、euler/simple；每隻 4 個 seed。
   - S / M：1024×1024 直接生成。
   - L / XL：1152×768 → RealESRGAN_x4plus_anime_6B ×4 → Lanczos 1536×1024。
   - MINIBOSS / BOSS：1152×864 → RealESRGAN_x4plus_anime_6B ×4 → Lanczos 2048×1536。
   - 白底 → flood fill + guide mask + 封閉白洞清理 → 透明、85% 闊、底部對齊基線。
3. `tools/comfyui/make_monster_contact_sheets.py`：每隻怪物 2×2 contact sheet。
4. `tools/comfyui/finalize_monster_sprites.py`：由揀選候選 normalize 出最終 11 張 PNG、`final_picks.json` 及 `final_monster_lineup.png`。

## 檔案位置

- Guides：`docs/renders/monster_redesign/guides/guide_{id}.png`
- 白底原圖：`docs/renders/monster_redesign/raw/{id}/monster_{id}_{class}_cand{1..4}_raw.png`
- 透明候選 PNG：`assets/monsters/candidates/{id}/monster_{id}_{class}_cand{1..4}.png`（`.gdignore`）
- 逐隻 contact sheet：`docs/renders/monster_redesign/candidates/contact_{id}.png`
- 驗證／seed manifest：`docs/renders/monster_redesign/candidates/candidates_validation.json`、`docs/renders/monster_redesign/candidates_manifest.json`
- 最終 sprite：`assets/monsters/monster_{id}_{size_class}.png`（11 張）
- 舊程序 3D 棱柱素材備份：`assets/monsters/legacy/`（`.gdignore`）
- 最終並排圖：`docs/renders/monster_redesign/final/final_monster_lineup.png`（11 怪 + VESPER cutout 第 12 格對照）
- Phase F QA：
  - `final/qa/01_mixed_formation_grid_7cols.png`：Stage 1 7 欄格網、S/M/遠程/L/XL 混合隊形＋精英金邊底座／王冠
  - `final/qa/02_minibosses_grid_8cols.png`：Stage 2 8 欄格網、BOG TYRANT 3×2＋THORN ORACLE 4×2
  - `final/qa/03_gravemaw_grid_9cols.png`：Stage 3 9 欄格網、GRAVEMAW 6×3
  - `final/qa/bounce_four_sides.log`：MIRELING (M 1×1) 與 STONEBRUTE (L 2×1) 四邊＋角位反彈 log
  - `final/qa/showcase/`：正常遊戲鏡頭 `qa_scroll_showcase.gd` 截圖（scroll gameplay／obstacles／miniboss／final boss／fixed mode）

## Phase F QA 重出指令

```powershell
$godot = 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe'
& $godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_phasef_showcase.gd -- --out=C:/Users/user/abyss-ballade/docs/renders/monster_redesign/final/qa
& $godot --headless --path . --script res://tools/qa_phasef_bounce.gd
& $godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_scroll_showcase.gd -- --out=C:/Users/user/AppData/Local/Temp/opencode/pf_showcase
```

## Phase F 相關文件

- 完整規格、數據表、實作及測試結果：`docs/MONSTER_REDESIGN.md`（第 6、7、8 節）
