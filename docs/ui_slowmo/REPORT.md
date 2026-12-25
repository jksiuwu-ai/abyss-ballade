# UI 鍵盤提示清理 ＋ 血條紅色系 ＋ UI 對齊置中 ＋ 戰場擴大慢動作

## 1. 移除 UI 上所有鍵盤按鍵描述

實際鍵盤快捷鍵全部照舊有效，只係畫面上唔再顯示鍵位。

| 畫面 | 改動 |
|---|---|
| 角色選擇 | 卡片按鈕 `[1] 開始遊戲` → `開始遊戲`；底部 `點擊卡片或按 [1] [2] [3] 開始遊戲` → `點擊卡片開始遊戲`；工坊入口 `[T] 開啟` → `開啟` |
| 升級選擇 | 卡牌左上 `[1]/[2]/[3]` → `特殊球`／`遺物` 類型章；`點擊或按 [N] 選擇` → `點擊選擇`；`跳過 [S]` → `跳過`；`重抽 [R]` → `重抽`；`移除 [B] ×N` → `移除 ×N`；`取消移除 [B]` → `取消移除`；`[B] / [Esc]` 提示改成「點擊右上取消移除」 |
| 融合反應爐 | `進化 [E]`／`分裂 [X]`／`關閉 [G]` → `進化`／`分裂`／`關閉`；`[E] 進化至巔峰` → `可進化至巔峰`；`[X] 分裂` → `可分裂`；配方 `[1] 融合` → 配方編號 `01`＋`融合`；底部改成純點擊操作提示 |
| 暫停畫面 | 移除 `[P] 繼續遊戲`、`[R] 重新開始`、`WASD 移動／滑鼠 瞄準／F 自動射擊／空白鍵 新星`；改成可點擊按鈕 `繼續遊戲`／`重新開始`（付標題：返回戰鬥／放棄本局） |
| 結算畫面 | `[R] 再次踏上通道／重新點亮提燈`、`[T] 鍛造工坊` 改成可點擊大按鈕；`按 [T] 開啟工坊` → `點擊下方「鍛造工坊」開啟` |
| 鍛造工坊 | 卡片右上 `[1]`–`[6]` 與 `購買 [1]`–`購買 [6]` → 移除快捷鍵章、按鈕改 `購買`；底部 `[1]-[6] 或點擊…` → `點擊卡片購買…`；`關閉 [T]` → `關閉` |
| 除錯 overlay | `除錯 [F7] 模式… [F8] 捲速… [F9] 關閉` → `除錯 模式… 捲速…` |

### 新增可點擊操作

- 暫停：`_pause_resume_rect()`、`_pause_restart_rect()`，滑鼠左鍵／觸控可繼續或重開；鍵盤 `P`／`Esc`／`R` 不變。
- 結算：`_end_restart_rect()`、`_end_workshop_rect()`，滑鼠左鍵／觸控可再開一局或開工坊；鍵盤 `R`／`T` 不變。
- 角色選擇、升級、反應爐、工坊原有點擊 hit area 全部保留。

## 2. 血條全部改紅色系

- 玩家 HP 條：`C_HP_RED = #ff4054`、`C_HP_HI = #ff8f86`；`_player_hp_fill_color()` 全部血量區間（滿血／中血／低血／治療閃光）都保持紅色 dominant。
  - 低血（≤35%）保留紅色脈動（`#ff4054` ↔ `#ff6464`，加 `C_RED` 外圈呼吸光）。
  - 受擊回復閃光改用 `#ffb3ad` 淡紅，唔再偏白。
- Boss HP 條：`C_BOSS_HP_RED = #ff3d4f`；phase pips 保留原本 phase 色（按已批核方案）。
- XP 條、關卡進度條／Boss 進度條、金幣／材料 icon 唔改色。
- 低血警示 badge `!! 血量過低 !!` 保留紅色脈動，文字用真置中。

## 3. UI 對齊、字形垂直／水平置中、尺寸統一

- `scripts/combat/pixel_font.gd` 新增 `text_box_size()`、`draw_text_in_box()`：用真實字體 metrics（ascent／descent／字寬）計文字 bounding box，取代舊有 `7 * scale` cell 基準，做到真正視覺置中。
- `hud.gd` 新增 `_text_box()`／`_text_center()`／`_text_left_mid()`／`_text_right_mid()`；重寫以下畫面全部文字呼叫：
  - 玩家血量 panel（角色名、等級、HP 數字、`/ max HP`、自動射擊狀態）
  - 作戰進度 rail（區段標題、進度百分比、敵人計數、上限、首領資訊、時間、debug overlay）
  - 低血 badge、右上速度控制 caption、虛擬搖桿 caption
  - 角色選擇（標題、卡片、profile strip、工坊入口）
  - 升級選擇（存貨列、3 張卡、右側詳情、跳過／重抽大掣、移除 chip）
  - 融合反應爐（球槽、6 條配方、進化／分裂／關閉）
  - 暫停 overlay
  - 結算畫面（header、左側統計、材料 chips、右側永久獎勵、底部按鈕）
  - 鍛造工坊（header、貨幣 chips、6 張卡、購買按鈕、生涯紀錄、底部提示）
- 統一按鈕／卡片尺寸與對齊：
  - 暫停兩粒按鈕等闊等高等距、沿 x=640 對稱。
  - 結算底部兩粒按鈕改成等闊 `380×44`：restart `Rect2(254, 664, 380, 44)`、workshop `Rect2(646, 664, 380, 44)`，中間菱形 x=640。
  - 反應爐底部三粒按鈕（進化／分裂／關閉）同尺寸同 baseline、整行沿 x=640 對稱。
  - 升級畫面跳過／重抽同尺寸，沿左面板中線對稱。
  - 角色卡 `368×444`、工坊卡 `380×214`、工坊購買按鈕 `352×36`、速度按鈕同尺寸同 baseline。
  - 角色選擇提示移到 header y104 第二行，解除壓住 profile strip。
  - debug overlay 高度 64 → 92，容納真 metrics 多行文字。
  - 工坊 overlay 改不透明深藍底＋42% 氛圍層，結算／角色選擇畫面唔會 ghost through。
  - 移除進度 rail 上撞住進度條嘅 segment marker 文字。

## 4. 戰場擴大期間慢動作（前 1.2 秒 × 0.3，後 0.8 秒正常速度）

- 只限 pre-boss 擴闊 transition（`transition_expand_duration = 2.0` 秒，StageDirector `_preboss_expanding`）。
- 擴闊總長維持 2.0 秒（game-time），但慢動作只佔前 **60%（1.2 秒）**：`StageDirector.PREBOSS_SLOW_PORTION = 0.6`；`transition_elapsed >= 2.0 × 0.6 = 1.2` 即 `_sync_expansion_slow_motion(false)` 清除慢動作。
- 慢動作期間 `Engine.time_scale = 所選速度 × 0.3`：
  - 1X → 0.3X（前 1.2s），之後 0.8s 以 1X 完成
  - 2X → 0.6X（前 1.2s），之後 0.8s 以 2X 完成
  - 3X → 0.9X（前 1.2s），之後 0.8s 以 3X 完成
- 擴闊期間撳 2X／3X 只更新所選速度，effective time scale 即時變新所選速度 × 0.3（慢動作窗內）或即變所選速度（慢動作窗已過）；完成後用新所選速度。
- `start_run()`／reset／`_enter_segment`／`_reset_game_speed`／擴闊完成（自然完成、debug snap、boss phase 切換）都會清除慢動作 flag 並還原所選速度；CombatScene `_process` 另有防禦性 cleanup。
- 右上角速度 caption 慢動作窗內顯示實際速度（`擴闊中 0.3X`／`0.6X`／`0.9X`）加脈動色；過 1.2s 後即變回 `速度 NX`（擴闊仍在進行），完成後保持 `速度 NX`。
- 敵方生成集中度／生成規則不變（用戶明確取消該項）。

## 改動檔案

- `scripts/combat/hud.gd`
- `scripts/combat/pixel_font.gd`
- `scripts/combat/combat_scene.gd`
- `scripts/combat/stage_director.gd`
- `scripts/ui/draft_art.gd`（新增，升級頁程序 emblem）
- 新增 `tools/test_expansion_slow_motion.gd`（25 checks；1.2s／0.8s 分割）＋ `.uid`
- 新增 `tools/test_ui_pointer_controls.gd`（15 checks）＋ `.uid`
- 新增 `tools/test_ui_polish.gd`（16 checks：紅 HP、真置中、按鈕／卡片尺寸對齊）＋ `.uid`
- 新增 `tools/test_draft_ui.gd`（26 checks）＋ `.uid`
- 更新 `tools/qa_scroll_showcase.gd`、`tools/qa_march_showcase.gd`（相對時間 frame timing；scroll QA 加 03／03b 慢動作前後對照）
- `tools/ui_layout_baseline.json`：`draft_card_0` 更新為新幾何
- `docs/upgrade_screen/`（升級畫面截圖／報告更新）
- `docs/ui_slowmo/`（本報告、截圖、logs）

## 驗證

- **全部 31 套 `tools/test_*.gd`：2,673 pass、0 fail、0 script error**
  - `test_expansion_slow_motion` 25 / 25（1X／2X／3X、中途切速、固定模式、Stage 2→3、完成後保持所選速度）
  - `test_ui_pointer_controls` 15 / 15、`test_ui_polish` 16 / 16、`test_draft_ui` 26 / 26
  - `test_speed_controls` 60 / 60、`test_combat_hud_layout` 46 / 46、`test_phase2` 166 / 166、`test_phase4` 130 / 130、`test_phase5` 219 / 219、`test_scroll_mode` 306 / 306、`test_stage_director` 130 / 130
- `--headless --import`：exit 0、0 errors
- Rendered QA（windowed 1280×720，全部 0 errors）：
  - `qa_phase2_ui`：5 張（角色選擇、升級、Banish、暫停新按鈕、低血／治療）
  - `qa_phase4_ui`：5 張（反應爐按鈕與提示）
  - `qa_phase5_ui`：8 張（結算按鈕／工坊新按鈕／工坊無 ghosting）
  - `qa_scroll_showcase.gd`：10 張；`03_preboss_warning_widening`（0.9 game-sec）caption = `擴闊中 0.3X`、`ts=0.3`、`expanding=true`；`03b_preboss_widening_normal_speed_tail`（1.43 game-sec）caption = `速度 1X`、`ts=1.0`、`expanding=true`
  - `qa_march_showcase.gd`：10 張（pre-boss warning 於 0.9 game-sec 截圖）
  - `qa_draft_ui.gd`：9 張
  - `qa_vertical_hud.gd`：10 張（低血紅條、Boss phase2 紅條）
  - `qa_ui_skin.gd`：6 張、out-of-screen texts = 0
- Logs：同步存放於本目錄。

## 截圖

- `01_character_select.png` — 角色選擇（新對齊／真置中）
- `02_draft.png` — 升級選擇（真置中、雙面板、等闊大掣）
- `03_reactor.png` — 融合反應爐
- `04_pause.png` — 暫停（可點擊等闊按鈕）
- `05_settlement.png` — 勝利結算（紅色系以外不變；底部兩粒 380×44 等闊按鈕）
- `06_workshop.png` — 鍛造工坊（不透明背景、真置中）
- `07_expansion_slowmo_0_3x.png` — 擴闊 0.9s：`擴闊中 0.3X`
- `08_expansion_slowmo_tail_1x.png` — 擴闊 1.43s（慢動作已結束）：`速度 1X`，仍在擴闊
- `09_hud_red_low_hp.png` — 低血紅條＋紅色脈動＋低血 badge
- `10_hud_red_boss_hp.png` — Boss 紅條＋phase pips 保留 phase 色
