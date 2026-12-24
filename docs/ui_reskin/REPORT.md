# Dark Gold UI Reskin Report

日期：2026-12-25  
範圍：只改現有 UI 外觀。現有 UI 矩形、anchors、offsets、pivot、父子層級、節點次序、CanvasLayer、文字內容、按鈕數量與功能全部保持不變。

## 1. 已改檔案

- `scripts/combat/hud.gd`
  - 所有現有畫面（角色選擇、戰鬥 HUD、抽卡、融合爐、暫停、勝／負結算、工坊、Banner、低血警告、速度按鈕、除錯 overlay、網頁虛擬搖桿）改由共用 Dark Gold painter 繪製。
  - 現有 `_*_rect()`、hit-test、輸入處理、快捷鍵、signal 路徑不變。
  - `texture_filter` 只設在 HUD CanvasItem 為 `TEXTURE_FILTER_LINEAR`；3D 場景／角色貼圖無改。
- `scripts/combat/pixel_font.gd`
  - 保留檔名及 `text_width` / `line_height` / `draw_text` API 作相容層，內部已完全改為 Noto Sans TC / Noto Serif TC，刪除 5×7 像素字形、逐格 `draw_rect` 與關閉反鋸齒設定。
- `scripts/combat/ball_pool.gd`、`scripts/combat/combat_scene.gd`
  - 只加浮動傷害文字的顯示分類 passthrough（普通／暴擊／魔法）；傷害、數值、時間、位置不變。
- 新增 UI 系統：
  - `scripts/ui/ui_tokens.gd`
  - `scripts/ui/ui_skin.gd`
  - `scripts/ui/components/*.gd`（11 個可重用 Control 元件）
- 新增工具／QA：
  - `tools/build_ui_theme.gd`
  - `tools/ui_layout_snapshot.gd`
  - `tools/qa_ui_skin.gd`
  - `tools/qa_ui_state_sheet.gd`
  - `tools/test_ui_skin.gd`
- 新增資產：
  - `assets/ui/theme/dark_gold_theme.tres`
  - `assets/ui/fonts/NotoSansTC-VF.ttf`、`NotoSerifTC-VF.ttf`、OFL 授權
  - `assets/ui/icons/*.svg`

## 2. 版面對比結果

- `docs/ui_layout_before.json` 與 `docs/ui_layout_after.json` 逐 byte 相同。
- 收錄：2 個真實 Control 節點（`HUD/Vignette`、`HUD/HudView`）全部 anchors / offsets / pivot / rotation / scale / size / layer；另 57 個 HUD 面板、按鈕、條、槽位、格仔、警告 rect 與 hit-test 常數。
- 全部 position / size 差為 0px，無元素被移動或縮放。
- 18 組 before／after 疊加圖（`docs/ui_reskin/compare/`）顯示面板、按鈕、欄位邊界重疊；文字因改用 Noto 字體，字形不同，但仍在原本錨點及欄位內。

## 3. 已移除的像素 UI 元素

- 像素字體：5×7 ASCII 點陣字、`GLYPHS` 表、`_paint_ascii`、純 ASCII 像素路徑、關閉反鋸齒的設定全部移除。
- 像素邊框：`_cut_points` 鋸齒切角、2px 硬邊、像素鉚釘、棋盤式 Banner 邊、粗黑八方向描邊。
- 像素圖示／元件：`_draw_bitmap`、`_draw_sigil` 像素星、`_draw_orb_icon` 像素法球、`_orb_palette`、`_pixel_disc` 階梯圓、方塊狀 `_draw_chevron`、像素按鈕亮條。
- 硬邊屬性條、階段格、Boss 階段格、工坊等級格改成圓角金邊／漸變條。
- 剩餘 `draw_rect` 只畫 1–2px 分隔線或強調線；UI 內無 `TEXTURE_FILTER_NEAREST`、無像素字型表。
- 註：`pixel_font.gd` 檔名保留作 API 相容，內文已不是像素字體。

## 4. Theme、元件與圖示位置

- Theme：`assets/ui/theme/dark_gold_theme.tres`
  - `DarkGoldPalette`：由 `ui_tokens.gd` 產生，包含指定色票。
  - Type variations：`DarkGoldPanel`、`DarkGoldButton`、`IconButton`、`ResourcePill`、`PortraitCard`、`InfoCard`、`GridSelector`、`BottomNavItem`、`GoldToggle`、`GoldSlider`、`TooltipPanel`。
- 字體：`assets/ui/fonts/NotoSansTC-VF.ttf`、`NotoSerifTC-VF.ttf`（Google Noto，SIL OFL 1.1，附 `OFL-*.txt`）。
- 圖示：`assets/ui/icons/`（256×256 viewBox、圓角線端、白色可 tint）。
- 可重用繪製庫：`scripts/ui/ui_skin.gd`（圓角金邊面板、按鈕狀態、條、SVG icon、背景光暈）。
- 元件：`scripts/ui/components/`：
  `dark_gold_panel.gd`、`dark_gold_button.gd`、`icon_button.gd`、`resource_pill.gd`、`portrait_card.gd`、`info_card.gd`、`grid_selector.gd`、`bottom_nav_item.gd`、`gold_toggle.gd`、`gold_slider.gd`、`tooltip_panel.gd`。
- 因現有 HUD 是單一 CanvasItem 即時繪製，無新增任何 Control 子節點；上述元件已編譯及可用於未來 Control 畫面，現有畫面透過 `UiSkin` 共用同一套外觀。

## 5. 圖示新舊對照

| 新 SVG | 舊實作 | 目前使用位置 |
|---|---|---|
| `star_emblem.svg` | `_draw_sigil` 9×9 像素星 | 角色選擇標題兩側、工坊標題兩側；面板四角細星裝飾 |
| `orb_ball.svg` | `_draw_orb_icon` 9×9 像素球 | 角色選擇初始球、抽卡特殊球、融合爐槽位、融合配方材料／結果 |
| `currency.svg` | `_draw_small_diamond` 雙層菱形（貨幣位置） | 角色選擇存檔列、結算材料／永久獎勵、工坊貨幣晶片、費用列 |
| `arrow_left/right.svg` | `_draw_chevron` 方塊箭嘴 | 網頁左右虛擬搖桿外側引導箭嘴 |
| `arrow_up/down.svg` | 4px 方塊上下箭嘴 | 網頁搖桿上下方向提示 |
| `grabber.svg` | 無（新元件用） | `GoldSlider` 金色圓把手 |

未有實際功能的圖示（settings、camera、swap、preset、equipment、recommended_grid、formation_grid、heart_hp、energy_sp、timer、skill、upgrade、wave、enemy、magic/physical damage、lock、unlock、info、warning、check、close、back、pause、play）沒有硬加入 UI，因遊戲目前沒有對應圖示位置或系統。

## 6. 截圖位置

- before：`docs/ui_reskin/before/`（`p2` 角色選擇／抽卡／Banner HUD／暫停；`p4` 融合爐；`p5` 工坊／結算）
- after：`docs/ui_reskin/after/`（`p2`、`p4`、`p5`、`states`、`state_sheet`）
- 疊加對比：`docs/ui_reskin/compare/`（每張 before 對應 `*_ghost.png` 與 `*_edges.png`）
- 狀態表：`docs/ui_reskin/after/state_sheet/ui_state_sheet.png`（Normal / Hover / Pressed / Selected / Disabled / Focus、HP/SP/Boss 條、全部 SVG 48px／24px 三色）
- HUD 輔助狀態：`docs/ui_reskin/after/states/`（乾淨 HUD、低血、2X 已選、除錯 overlay、網頁搖桿、最終 Boss；文字界外檢查 0 筆）
- 文字 bounds 記錄：`docs/ui_reskin/text_audit.json`
- 測試 log：`docs/ui_reskin/test_logs/`

## 7. 文字字級調整

- 沒有任何字級縮減；字級仍依原 pixel scale 對應 12／14／21／28／35px，大標題使用 Noto Serif TC，內文／按鈕使用 Noto Sans TC，數字使用粗體 tabular 設定。
- 文字溢出檢查：所擷取畫面全部 `out_of_screen = 0`；所有文字內容、換行上限、對齊方式未改。

## 8. 未完成／已知事項

- 遊戲沒有獨立主選單、設定、隊伍／編隊、裝備、GridSelector、Toggle、Slider、Tooltip 畫面；依凍結規則沒有新增假畫面或假按鈕。相關只提供 Theme 定義及可重用元件。
- 現時沒有鍵盤焦點導航；Focus 外觀只在可重用 `DarkGoldButton`／狀態表展示，現有畫面沿用 Selected（Ban 模式、已選槽位、2X/3X 速度）作鍵盤狀態。
- before 截圖只覆蓋原有 QA 腳本可拍到的畫面；低血、網頁搖桿、Boss 右欄等輔助狀態為 after-only 新 QA 拍攝。
- 自訂游標屬原任務另一部分，未在此 UI 換皮內改動。
- ComfyUI 沒有使用；所有裝飾、面板、圖示皆為原創 SVG 或程式向量繪製，沒有 BrownDust2 素材、Logo、角色圖或拆包資源。

## 9. 驗證摘要

- 12 套原有測試：1450 PASS / 0 FAIL（`test_scroll_mode` 290/290）。
- 新 `test_ui_skin.gd`：14/14 PASS。
- `--headless --import`：exit 0、0 errors。
- 正常啟動 windowed / headless smoke：exit 0、0 errors。
- 渲染效能：6.89 ms/frame、145.0 FPS（48 enemies + 8 obstacles + pickups）。
- 未 commit、未 push。
