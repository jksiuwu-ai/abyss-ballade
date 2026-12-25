# Gates snapshot — 2026-12-26 (after PBR scene + CC0 + enemy rig rework)

Run: `godot --headless --path . --script res://tools/<test>.gd` for every `tools/test_*.gd`.

| Gate | Result |
|---|---|
| test_arena_bounds | 30 / 0 |
| test_cc0_credits (new) | 12 / 0 |
| test_combat_hud_layout | 46 / 0 |
| test_cutout_2d | 323 / 0 |
| test_draft_ui | 26 / 0 |
| test_enemy_base_polygon | 32 / 0 |
| test_enemy_no_knockback | 22 / 0 |
| test_enemy_poly_visual (rewritten → enemy rig gate) | 72 / 0 |
| test_expansion_slow_motion | 25 / 0 |
| test_pbr_scene (new, replaces test_anime_floor) | 27 / 0 |
| test_phase1 | 46 / 0 |
| test_phase2 | 166 / 0 |
| test_phase3 | 137 / 0 |
| test_phase4 | 130 / 0 |
| test_phase5 | 219 / 0 |
| test_player_rig25d | 58 / 0 |
| test_player_visual_scale | 24 / 0 |
| test_rig25d | 92 / 0 |
| test_rigby25d | 103 / 0 |
| test_scale_and_boss_line | 24 / 0 |
| test_scene_atmosphere | 40 / 0 |
| test_scroll_inworld_expansion | 28 / 0 |
| test_scroll_mode | 306 / 0 |
| test_scroll_sides | 16 / 0 |
| test_speed_controls | 60 / 0 |
| test_stage_director | 130 / 0 |
| test_telephoto_camera | 12 / 0 |
| test_ui_pointer_controls | 15 / 0 |
| test_ui_polish | 16 / 0 |
| test_ui_skin | 14 / 0 |
| test_vesper3d | 243 / 0 |
| test_vesper_facing | 114 / 0 |
| test_web25d | 53 / 0 |
| test_web_joystick | 82 / 0 |

Total: **34 gates, all pass**. Removed: `test_anime_floor.gd` (anime floor superseded by realistic PBR environment).
