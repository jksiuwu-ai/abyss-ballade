# Mild Telephoto Camera (減弱近大遠小)

> 後續更新：卷軸模式已改為固定 30° 鏡頭＋場邊外移擴闊（唔再跟 stage zoom），詳見 `../scroll_expansion/REPORT.md`。本文保留為 4f4ba44 當時嘅紀錄；固定 legacy 模式仍使用本文所述嘅 stage zoom。

## 做法

- 鏡頭保持 Perspective，唔係正交，保留立體感。
- 垂直 FOV 由 **52° 收窄至 30°**，鏡頭沿視線方向拉遠，並按每個 zoom／壓力狀態解算鏡頭位置，令螢幕頂／底對應嘅地面 Z 同舊 52° 鏡頭完全一致。
- 基礎鏡頭位置：`(0, 34.52, 21.92)`（舊：`(0, 17, 11)`）；pitch 維持 `-52.3°`。
- 固定 30° 長焦：Stage 1／2／3 只移動鏡頭位置，唔再放大 FOV。
- 霧氣密度除以鏡頭拉遠倍率；陰影最遠距離增至 130；near 0.5、far 220。
- 所有 gameplay bounds（top boundary、spawn line、escape line、player 範圍、tile pool 覆蓋）保持不變。

## 效果

- 同一 2u 闊物件放喺近處 `z=5.5` 同遠處 `z=-19`，螢幕闊度比由舊鏡頭大約 **2.0–2.2×** 減至約 **1.41×**。
- 左右對稱位置比例完全相同。
- Base／Stage 2／Stage 3／最終 Boss 壓力下嘅地面可視窗口與舊鏡頭一致：
  - Base：`top=-23.397, bottom=7.479`
  - Zoom 1.22：`top=-33.769, bottom=10.088`
  - Zoom 1.30：`top=-38.300, bottom=11.119`

## 驗證

- 新 `test_telephoto_camera.gd`：**12 / 12 PASS**
- 全部 18 套 `tools/test_*.gd`：0 failures、0 script errors
  - 包括 `test_scroll_mode` 301/301、`test_scroll_sides` 14/14、`test_enemy_no_knockback` 22/22、`test_phase3` 137/137、`test_stage_director` 130/130。
- `--headless --import`：0 errors
- Windowed smoke：0 errors
- Render QA：`qa_scroll_showcase` 9 張、`qa_march_showcase` 10 張，0 errors
- 效能：`6.67 ms/frame、150.0 FPS`（48 enemies + 8 obstacles + pickups）

## 截圖

- Before：`docs/telephoto/before_scroll_gameplay.png`
- After（scroll）：`docs/telephoto/after_scroll/`
- After（march）：`docs/telephoto/after_march/`

未 commit、未 push。
