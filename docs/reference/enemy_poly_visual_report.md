# 敵人純 Polygon2D 分層風格化視覺（EnemyPolyVisual）

> **已於 2026-12-26 被取代**：11 個敵人已改為逐物種獨立 rig（`EnemyRig25D` + `EnemyRig2DBase` 子類），
> 底座多邊形機制併入 rig，`enemy_poly_visual.gd` 已刪除。見 `docs/reference/enemy_rig_report.md`。
> 此文件保留作歷史記錄。

日期：2026-12-25  
狀態：**已完成第一款精緻設計，套用到全部 enemy kind（同骨架、按 kind 色盤變化）**；未 commit。

## 目標
- 「不依賴外部圖片」：完全移除敵人舊 PNG sprite 流程（`assets/monsters/monster_*.png` 已刪除），改用**純程式生成 `Polygon2D` 分層角色**。
- 保留碰撞、AI、數值、pool、血條、telegraph ring、footprint 公式不變，只重做視覺。

## 架構
敵人係 `Node3D` 戰鬥世界（`scenes/combat/enemy.tscn` → `scripts/combat/enemy.gd`）。因為 `Polygon2D` 係 2D 節點，做法同 Player 2.5D rig 一致：
`EnemyPolyVisual`（Node2D，512×512 設計空間）放入透明 `SubViewport PolyViewport` → `ViewportTexture` 貼落原本 billboard `ModelPivot/MonsterSprite`（`Sprite3D`）。
- 512×512（boss／miniboss 用 768×768，`_poly_px` 按 footprint 自動選）；`_tex_world_w = fw / 0.85`、`_tex_world_h`、`sprite.position`、`visual_top_y`、`hit_half_extents`、`footprint` 全部保持原公式 → 所有既有 gameplay／grid／HUD 測試不變。
- `enemy.gd` 改動：`_build_sprite_rig()` 建 `PolyViewport + EnemyPolyVisual`（取 `body_color／bar_color／accent_color／definition.base_color` ＋ kind）；`_update_visual()` 額外呼叫 `_poly_visual.update_anim(...)` 同 `set_flash(...)`；`_apply_boss_phase_visual()` 呼叫 `set_accent(core_col)`；`_trigger_flash／_clear_flash／prepare_for_pool／reactivate` 同步 reset／停開 viewport。
- 已移除 `_placeholder_texture()`、`EnemyDefinition.sprite_path()` 同 11 張 `assets/monsters/monster_*.png`（+ `.import`）；`assets/monsters/candidates`、`legacy` 冇用、未刪。

## 角色設計（EnemyPolyVisual，`scripts/combat/enemy_poly_visual.gd`）
512×512 設計空間，角色置中 x=256、腳底 y≈496；每個部件由多頂點手繪感多邊形組成（弧線 12–26 點、尖端銳角），每個填色多邊形背後用 `Geometry2D.offset_polygon()` 生成深色描邊多邊形。全部部件：
`ShadowBase`（影底／地面影池，22 點鋸齒橢圓）
`Cloak`（披風：主披風 38 點＋內層＋左右摺痕高光＋rim）＋ `TailL`／`TailR`（左右下擺破爛尾，可獨立擺動）
`LegL`／`LegR`（腿甲：大腿甲、暗面、高光、膝甲＋膝寶石、脛甲、尖頭靴、靴尖高光、靴口飾帶）
`Torso`（破爛底裙 14 點、摺痕、裙甲板×2＋鉚釘、胸甲 16 點、暗面、胸口高光／脊線、肩帶、領甲、頸影、腰帶、腰扣、發光寶石＋glow）
`ArmL`（上臂、肘甲、前臂、高光、拳甲、3 爪）／`ArmR`（上臂、前臂、高光）
`ShoulderL`／`ShoulderR`（肩甲尖刺、尖刺高光、肩甲本體、冠脊、高光弧、下緣、鉚釘）
`Head`（兜帽角×2＋高光、兜帽外 18 點、內層、摺痕高光×2、帽簷拱形飾邊、面罩、額甲、頰部高光、鼻脊、下巴尖刺、怒眉×2、臉部暗腔）
`Eyes`（發光眼：眼窩×2、眼形多邊形×2、白熱瞳孔×2、柔和 glow×4；可眨眼）
`Weapon`（長柄、柄高光、尾刺、護手、護手高光、新月形刃 17 點、刃脊暗面、刃緣白高光、側鉤、寶石＋glow＋星點）
`Grip`（握持護手甲、指節、飾帶）
- 部件數：**>100 個 Polygon2D**（>30 個 ≥8 頂點、最大 38 點，零軸對齊長方形）。
- 配色：由 enemy 定義色盤推導 5 階金屬色（dark/mid/light/hi/outline）、布料色（cloth dark/mid/light）、trim、accent；每個 kind 自動唔同色系（mireling 綠、skitter 粉、brute 藍紫、thorncast 青綠、gloamjelly 青、motejelly 藍青、sporevent 紫、sporeling 橙棕、gravemaw 桃紅）。

## Shader
- `shaders/enemy_poly.gdshader`（canvas_item）：`flash`（受擊白閃，`hit_flash_left/0.06` 驅動）、`light_top_y／light_bottom_y／top_strength／top_light_color`（由頂部向下嘅柔和受光漸層）、`bottom_shade`（底部環境暗階）、`rim_strength／rim_color`（輪廓補光）、`flash_color`。
- `shaders/enemy_poly_glow.gdshader`（canvas_item，`blend_add, unshaded`）：`intensity` 由程式控制脈動（idle 呼吸、windup 加亮、hit 加亮）；眼部、腰寶石、武器寶石／星點都用佢。

## 動畫（程序化，`update_anim(t, moving, speed_mult, windup_w, lunge_w, hit_punch, spawn_w)`）
- 呼吸：Torso scaleY ±2.2%、position y ±1.6px；Head 微 tilt／bob；Shoulder 反相 ±2°；Arm ±1.8°。
- 披風：Cloak 繞頸 pivot ±2°（移動時加 ±3.4° 快擺）、scale 呼吸；TailL／TailR 相位差 ±3.6°（移動 ±6°）、hit 時 +2.4°。
- 武器：Weapon 待命 ±3.8° 慢擺＋移動快擺 ±3°；windup −15° 抬後、lunge −8° 前刺＋位移；hit +6° 回彈。
- 眼：每 3.7s 眨眼一次（Eyes scaleY → 0.06）；glow `intensity = 0.86 + 0.20 sin + 0.55 windup + 0.30 hit + 0.25 move`；boss 相位色 `set_accent(core_col)` 會更新全部 glow + 寶石。
- spawn：root 由 0.86→1.0 pop；死亡沿用 `enemy.gd` `_pivot` scale 收縮＋`_sprite.modulate` 淡出 tween。

## 測試／QA
- `tools/test_enemy_poly_visual.gd`（headless gate）→ **64 pass / 0 fail**：structure（Sprite3D ViewportTexture、PolyViewport 512、PolyVisual、footprint 不變、無 legacy nodes）、15 個 named parts、>100 polygons／≥30 rich／≥25 outlines／無長方形、fill+glow shader 參數、呼吸／披風／尾／武器／眨眼／移動差異／windup、hit flash shader、palette per kind、boss 768 viewport、boss phase accent、pool disable／reactivate enable、9 kinds instantiate。
- `tools/qa_enemy_poly.gd`（windowed）→ `docs/renders/demon_girl/enemy_poly/`：狀態 5 張（idle／moving／windup／hit_flash／lunge）＋9 kinds palette；總表 `sheet_enemy_poly.png`；實機 showcase `ingame_showcase.png`（combat scene 內 mireling／skitter 眨眼／brute／thorncast／gloamjelly／GRAVEMAW）。
- `tools/test_scroll_mode.gd` 更新 `monster_sprite_rig_textures_footprints_and_no_legacy_prisms`：改為驗 `ViewportTexture` + `PolyViewport/PolyVisual`（≥40 polygons）。
- 重跑 gates：`test_scroll_mode` 306/0、`test_scroll_inworld_expansion` 28/0、`test_scroll_sides` 16/0、`test_phase1–5` 46/166/137/130/219、`test_enemy_no_knockback` 22/0、`test_arena_bounds` 30/0。

## 待做
- 用戶睇完效果後：再按 kind 做**不同輪廓變體**（例如 jelly 類圓潤、skitter 細小多足、boss 加角冠／翼）；目前所有 kind 共用同一「兜帽甲冑死神」輪廓，只係色盤／大小唔同。
- 可微調：角刺粗少少、眨眼期間 glow 亦可同步收細。

## 後續（2026-12-25）
- 已加：每個 kind 專屬 convex 多邊形地面底座（視覺＋波碰撞）、瞄準預覽敵人底座反彈、玩家視覺體型 -30%。詳見 `docs/reference/enemy_base_polygon_report.md`；角色輪廓變體仍未做。
