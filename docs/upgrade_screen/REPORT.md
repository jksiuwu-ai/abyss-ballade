# 升級選擇畫面改版（深藍暗金 × 雙面板）

> 後續更新：已移除所有 UI 鍵盤按鍵提示（卡牌 `[1]/[2]/[3]` 改為 `特殊球`／`遺物` 類型章、
> 按鈕改 `跳過`／`重抽`／`移除 ×N`、提示改純點擊文字），所有文字改用真實字體 metrics
> 置中（`PF.draw_text_in_box`），詳見 `../ui_slowmo/REPORT.md`。
> 鍵盤快捷鍵實際功能不變。以下保留原始版面設計紀錄。

參考 BALL x PIT 升級畫面的「存貨＋圖示卡牌＋右側詳情」資訊層次，但排版改成我哋自己嘅
**非對稱深藍暗金雙面板**，唔係照搬參考圖：

- 左面板較闊（724px）：角色頭像／存貨列、3 張大圖示卡、兩粒並排大掣。
- 右面板較窄（488px）：選中升級嘅詳情，包括大型徽章、名稱、等級膠囊、tagline、
  完整效果數值；卡牌 hover 實時更新。
- 保留本作 Dark-Gold 視覺語言（深藍漸層＋金框＋星芒／菱形飾件），
  冇跟參考圖改用暖棕石板底色。

## 左面板

- 移除舊有全寬 header，改成面板內標題：「升級 // 等級 NN」＋「選擇一項升級」＋
  「可選 N 項」膠囊。
- **存貨列**（唯讀，不影響玩法）：
  - 角色頭像框：VESPER 用現有 `aim_0/body_texture.png` 上半身立繪裁切；
    RAPIDIST／PIERCER 用代表色菱形徽章＋起始球 icon。
  - 角色名、tagline、等級。
  - 4 格特殊球＋4 格遺物（跟 `ball_pool.special_slots`／`upgrade_manager.passive_slots`），
    每格顯示專屬 emblem、定義色外框、右下等級數字；空格顯示暗菱形。
  - 金幣 icon＋數量（`um.gold`）。
- **3 張升級卡**（保留 3 個選項，唔改成參考圖 4 張）：
  - 每張 216×296；左上 `特殊球`／`遺物` 類型章（原快捷鍵牌已移除）。
  - 右上 `NEW!`（新物品）或 `Lv 1→2`／`Lv 2→3`（升級）ribbon。
  - 中央 88px 圓形徽章＋程序繪製專屬 emblem。
  - 名稱為主視覺，下面顯示 tagline（最多兩行）；底部「點擊選擇」提示。
  - Focus 用物品色邊框＋淡光，hover 用更亮金框＋呼吸光；Banish 模式全部紅框＋
    「點擊永久移除」。

## 右面板（選中升級詳情）

- 上方 kicker：`新特殊球！`／`特殊球升級！`／`新遺物！`／`遺物升級！`，
  兩側金色短線＋菱形裝飾。
- 大型 96px 圓形徽章（與卡牌同一 emblem），下面係升級名稱（serif 大字）。
- 等級膠囊（例：`等級 2 → 等級 3`）、tagline。
- 分隔線＋「新獲得效果」／「下一等級效果」標籤，下面係詳細效果正文：
  - 3 級字号（21px serif）自動換行、居中，內容過長時自動 fallback 2 級字号。
  - 顯示用 `->` 轉成 `→`，資料本身不變。
- 底部提示：`預覽 02 / 03 · 滑鼠移過卡牌切換詳情`；Banish 模式變成紅色取消提示。

## 按鈕與操作

- 左面板底部兩粒並排大掣（用户確認方案）：
  - 左：`跳過`，副標 `+10 金幣 · 回復 12% 生命`。
  - 右：`重抽`，副標 `免費 x2 · 之後 15 金幣`／`花費 30 金幣`／
    `金幣不足 · 需要 N`；金幣不足時 disabled 外觀。
- `移除 ×N` chip 放喺 header 右側；Banish 模式變成紅色 `取消移除`，
  顯示剩餘次數。
- 操作與規則完全不變（鍵盤快捷鍵保留但唔再顯示喺 UI）：
  - `1/2/3` 揀卡、`R` 重抽、`B` 移除、`S` 跳過、`Esc` 取消 Banish。
  - 滑鼠／觸控點擊、300ms draft input guard、暫停、Web 雙桿模式。
  - 重抽／升級數值、draft 機率、banish 替換、pending level-ups 全部沿用
    `upgrade_manager.gd`。

## 程序繪製 Emblem（`scripts/ui/draft_art.gd`）

全部 runtime 用 CanvasItem primitives 畫，無新增圖檔、無 AI 圖：

- 特殊球：鋸齒鋸刃（serrated）、火焰（ember）、六角冰晶（frost）、毒泡群（venom）、
  閃電（spark）、青銅重球（heavy）、胞囊群（brood）、炸彈＋引線（bomb）、通用球。
- 遺物：三重加速箭（rapid_trigger）、疾風靴（swift_boots）、U 形磁鐵（magnet_core）、
  準星（crit_lens）、彈簧＋上箭嘴（launch_spring）、反彈菱形（ricochet_rune）、
  爆破星（blast_powder）、愛心＋十字（vitality）、盾牌（plating）、屍爆星（corpse_charge）、
  通用菱形。
- 徽章外圈：深藍圓盤、物品色雙環、四向金菱形釘；跟物品 `color` 定義同步。

## 改動檔案

- `scripts/ui/draft_art.gd`（新增）＋ `.uid`
- `scripts/combat/hud.gd`
  - draft rects：`_draft_left_panel_rect`／`_draft_right_panel_rect`／
    `_draft_card_rect`／`_reroll_rect`／`_banish_rect`／`_skip_rect`
  - 新 panel／roster／emblem／card／detail／chip／big-button 繪製
  - `_draft_focus_index` hover 預覽、reset 時機
- `tools/test_combat_hud_layout.gd`：更新 `_draft_card_rect(0)` 期望值
- `tools/test_phase2.gd`：改用新 rect center 檢查按鈕 hit area
- `tools/ui_layout_baseline.json`：`draft_card_0` 更新為新幾何（其餘 UI 不變）
- `tools/test_draft_ui.gd`（新增，26 checks）＋ `.uid`
- `tools/qa_draft_ui.gd`（新增，9 張 rendered QA）＋ `.uid`
- `docs/upgrade_screen/`（before／after 截圖、logs、本報告）

## 驗證

- 全部 **31 套 `tools/test_*.gd`：2,673 pass、0 fail、0 script error**
  - 包括 `test_draft_ui` 26、`test_phase2` 166、`test_combat_hud_layout` 46、
    `test_scroll_mode` 306、`test_ui_skin` 14、`test_web_joystick` 82、
    `test_expansion_slow_motion` 25、`test_ui_pointer_controls` 15、
    `test_ui_polish` 16。
- `--headless --import`：exit 0、0 errors。
- `tools/qa_draft_ui.gd`（windowed 1280×720）：**9 張截圖、0 errors**
  - fresh VESPER run（新球／新遺物／升級卡混合）
  - 滿存貨（4 特殊球＋4 遺物＋金幣 72）
  - 真滑鼠 hover 第 3 張卡 → focus=2、右側詳情即時切換
  - Banish mode 紅框／紅 chip／底部提示
  - 無免費重抽＋金幣不足 disabled reroll
  - 付費重抽花費 30 金幣
  - 全部 18 款特殊球／遺物 emblem 覆蓋（07／08 圖）
  - RAPIDIST 菱形徽章肖像 fallback
- `tools/qa_vertical_hud.gd`：draft overlay snapshot 正常、0 errors。
- 未改動 `upgrade_manager.gd` 任何數值／規則。

## 截圖

- 舊版：`before_draft.png`
- 新版：`after/01_fresh_draft_new.png` … `after/09_rapidist_crest.png`
- Logs：`qa_draft_ui.log`、`test_draft_ui.log`
