# 敵人 Rig 重製 + 多邊形底盤融入角色 Rig（2026-12-26）

狀態：已完成，未 commit。依據 2026-12-26 確認：每個物種獨立 2D 分層 Polygon2D rig（SubViewport → billboard），底座多邊形機制併入 rig。

## 1. 新架構（`scripts/combat/enemy_rig/`）
- **`enemy_rig.gd` — `EnemyRig25D`（Node，掛在 enemy 名下 `EnemyRig`）**：
  - **底座機制**：`EnemyRig25D.compute_base_polygon(shape, size, fw, fd)`（由 `HitShape.local_polygon` + footprint clamp 搬入）；`enemy._setup_base_polygon()` 向它拿結果；rig 以同一 `base_polygon_local` 建 `EnemyBaseVisual`（`BasePolygon`）——單一來源，11 個形狀（5/3/8/4/7/4/9/6/10/4/4 邊）與 64 條反彈邊數值完全不變。
  - **2D rig 管線**：`PolyViewport`（透明 SubViewport，512；boss／miniboss 768）→ `PolyVisual`（物種 `EnemyRig2DBase` 子類，scale = poly_px/512）→ `MonsterSprite`（billboard Sprite3D，85% 寬 fit、線性 mipmap）。`render_priority = 7` 令角色畫在半透明底座層之上；Brute 的 billboard 直接以石甲頂面為腳底錨點。
  - 亦建 `BlobShadow`、`AttackTelegraph`（程序 ring）、boss `PhaseGlow`；全部掛在 host enemy 下，維持 `ModelPivot/MonsterSprite`、`PolyViewport/PolyVisual`、`BasePolygon` 路徑兼容。
  - `set_boss_phase(phase_index, core_col)` 同步 rig glow、相位變體與底座 accent。
- **`enemy_rig_2d_base.gd` — `EnemyRig2DBase`**：共用調色盤（由 body/bar/accent/base colour 衍生 20+ 色）、`enemy_poly.gdshader` / `enemy_poly_glow.gdshader` 材質、Polygon2D 輔助（`_add` 自動描邊＋上下漸層、`_add_glow`、`_plate`、`_add_eyes`、`_loc`、`_oval`、`_arc`）、`update_anim()`（統一 state：t/moving/speed/windup/lunge/hit/spawn/dead）、`set_flash`、`set_accent`、`set_phase`、`reset_state`、`count_polygons`、`direct_parts`。
- **`enemy.gd`**：`_build_sprite_rig()` 精簡成建立 `EnemyRig25D` 並把回傳 refs 指派返 `_pivot/_sprite/_poly_viewport/_poly_visual/_base_visual/_ring/_phase_glow/...`；`_apply_boss_phase_visual()` 加 `_rig.set_boss_phase()`。其餘 pool／reactivate／flash／boss 相位／`_update_visual` 邏輯不變。
- 刪除 `enemy_poly_visual.gd`（通用傀儡）與 `qa_enemy_poly.gd`。

## 2. 逐物種骨架（11 個身份，全部唔同 silhouette／parts／pivots）
| 身份 | rig | variant | 主要 parts / 特色 | 底座 | 多邊形數 |
|---|---|---|---|---|---|
| mireling | `rig_mireling.gd` | — | ShadowBase, BackSpines, LegL/R, Body, ArmL/R, Club, Head（Eyes/Jaw 子件）— 弓背沼澤哥布林、長耳、象牙、骨棒 | pentagon (5) | 77 |
| skitter | `rig_skitter.gd` | — | ShadowBase, 6 節足 LegL/R0-2, SpineRidge, Carapace, Head, MandibleL/R — 6 足甲蟲、交替三足步態 | triangle (3) | 95 |
| brute | `rig_brute.gd` | — | ShadowBase, BackSpires, LegL/R, Torso(Core), Head(Eyes), Crown, ShoulderL/R, ArmL/R — 巨石魔像、胸口核心 | 八角石甲 (8) | 71 |
| bog_tyrant | `rig_brute.gd` | `tyrant` | 同 brute + 黃金三尖冠、額外圖騰柱、768 viewport | rect (4) | 78 |
| thorncast | `rig_thorncast.gd` | — | ShadowBase, Halo(空), ArmR, Staff(StaffOrb), ArmL, SeedOrb, Cloak(Hem), Hood(Eyes, Mask) — 荊棘法袍術士 | diamond (4) | 69 |
| thorn_oracle | `rig_thorncast.gd` | `oracle` | 同 thorncast + 黃金神諭面具、HaloRing、3 個環繞 OracleOrb、768 viewport | kite (4) | 85 |
| gloamjelly | `rig_jelly.gd` | `gloam` | ShadowBase, 6 Tendril, Skirt, Bell, Crown(5 尖冠 frill), Core — 大型水母 | heptagon (7) | 62 |
| motejelly | `rig_jelly.gd` | `mote` | ShadowBase, 4 Tendril, Skirt, Bell, Crown(觸角), Core — 小水母 | trapezoid (4) | 42 |
| sporevent | `rig_sporevent.gd` | — | SporePuff0-3, Roots(5 根), Stem(4 節環+rune), PodL/R, Vent, Cap — 蘑菇圖騰要塞 | nonagon (9) | 78 |
| sporeling | `rig_sporeling.gd` | — | LegL/R, Body(Eyes), ArmL/R, Sprout, SporePuff, Cap — 小蘑菇蹦跳怪 | hexagon (6) | 48 |
| gravemaw | `rig_gravemaw.gd` | — | 6 Tendril, ClawL/R, MawCore, Skull(HornL/R, Eyes, upper fangs), Jaw(lower fangs), CrystalCrown(5 水晶) — 最終 Boss 巨口；`set_phase` 令顎開啟／水晶冠隨階段變大 | decagon (10) | 140 |

## 3. 動畫 / 狀態
- 全部物種各自 `_animate()`：idle 呼吸／擺動、移動步態、windup（蓄力／張口／抬武器／核心發亮）、lunge（前衝／咬合／重擊）、hit（後仰＋白閃）、spawn pop、死亡收起。
- 底座唔跟 `ModelPivot` bob/pop。原有半透明底座繼續同步脈動／加亮／閃白／spawn pop；Brute 石甲固定尺寸，斜面用石紋及明暗區分，冇發光圈。
- Boss 相位：`_apply_boss_phase_visual()` → `EnemyRig25D.set_boss_phase(idx, core_col)` 更新 rig glow polys、Gravemaw 顎／水晶冠、底座 accent、PhaseGlow。

## 4. 驗證
- 精英敵人 HUD 已移除金色方框，保留頭頂小王冠及 rig 嘅多邊形底座。
- 重寫 gate **`tools/test_enemy_poly_visual.gd`（Enemy rig gate）→ 72/0**：
  - 11 個身份各自 `EnemyRig` 建立、viewport 尺寸（512／768）、`Sprite3D` ViewportTexture billboard、rig_kind／species／variant 對應、parts 齊全、polygon 預算（42–140）、9 種骨架 layout、調色盤差異。
  - 底座整合：`rig.base_polygon_local == enemy.base_polygon_local == compute_base_polygon().polygon == BasePolygon.polygon`，Brute 1 個石甲 mesh、其餘 6 層 mesh；edge 數正確、pivot bob 唔影響底座。
  - 每個物種 idle→move／hit 有動畫變化；flash/accent 傳播到 glow polys；Gravemaw 768 + Jaw/MawCore/CrystalCrown + 相位 accent；Boss 相位更新 rig＋底座；Bog Tyrant 金冠、Thorn Oracle 面具＋Halo；pool disable／reactivate 正常。
- `test_enemy_base_polygon.gd` → 32/0（不變）；`test_scroll_mode.gd` → 306/0；`test_scale_and_boss_line.gd` → 24/0；全套 **34 gates pass**。
- QA：`tools/qa_enemy_rigs.gd` → `docs/renders/enemy_rigs/` 22 張 + `sheet_enemy_rigs_idle.png`、`sheet_enemy_rigs_states.png`（11 隻 idle、windup/move/hit、boss 三人組、regular 全員、abyss gameplay）。
- 實機檢查：dawn 近鏡見齊 11 個 rig 同各自底座；dusk／abyss gameplay 配對 readability 正常。
- Brute 試作：抬高拳頭，保留手臂 pivot；貼地石甲沿同一八角碰撞輪廓向內斜切，使用已入庫嘅 CC0 ambientCG `Rock051`。實機對照：[近鏡](../renders/enemy_rigs/brute_stone_plate/idle.png)、Abyss [正面反彈](../renders/enemy_rigs/brute_stone_plate/front_abyss.png) 同 [斜角反彈](../renders/enemy_rigs/brute_stone_plate/bevel_abyss.png)。

## 5. 已知可調
- 各 rig 以代碼繪製多邊形（全部自製、無外部圖）；如要更精緻可再加 parts／貼圖細節。
- Gravemaw／Sporevent 世界尺寸好大（跟 footprint / 85% 規則），係原本設定；影響只在近鏡觀感。
