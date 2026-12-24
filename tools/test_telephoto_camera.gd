extends SceneTree
## Verifies the mild telephoto camera: framing/ground bounds match the legacy lens while
## near-vs-far perspective size falloff is clearly reduced.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.02) -> bool:
	return absf(a - b) <= eps


func _sprite_px_width(z: float) -> float:
	# Horizontal screen-space pixel width of a fixed 2-world-unit-wide object at ground z.
	# Horizontal projection is a direct 1/depth scale, so it isolates perspective falloff.
	var a: Vector2 = _combat.camera.unproject_position(Vector3(-1.0, 1.2, z))
	var b: Vector2 = _combat.camera.unproject_position(Vector3(1.0, 1.2, z))
	return absf(a.x - b.x)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_combat.start_run("wanderer")
	_combat.stage_director.set_director_paused(true)
	await process_frame

	var cam: Camera3D = _combat.camera
	_check(cam.projection == Camera3D.PROJECTION_PERSPECTIVE, "camera_stays_perspective_for_mild_telephoto")
	_check(_near(float(cam.fov), float(_combat.TELEPHOTO_FOV_DEG), 0.01) and cam.fov < 35.0, "telephoto_lens_is_30deg", "fov=%.3f" % cam.fov)
	var base_pose: Vector3 = _combat._solve_telephoto_pose(1.0, 1.0, 0.0)["pos"]
	_check(_near(float(cam.position.y), base_pose.y, 0.02) and _near(float(cam.position.z), base_pose.z, 0.02) and cam.position.y > 30.0, "camera_pulled_back_along_view_line", "cam=(%.2f,%.2f)" % [cam.position.y, cam.position.z])
	_check(_near(float(cam.rotation.x), deg_to_rad(-52.3), 0.01), "camera_pitch_unchanged")

	# Legacy framing preserved: same ground window as the old 52° camera at base/zoom.
	var top0: float = float(_combat.get_screen_top_ground_z())
	var bot0: float = float(_combat.get_screen_bottom_ground_z())
	_check(_near(top0, -23.3969, 0.03) and _near(bot0, 7.4795, 0.03), "base_ground_framing_matches_legacy", "top=%.3f bottom=%.3f" % [top0, bot0])
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.2, 1.22, true)
	await process_frame
	var top122: float = float(_combat.get_screen_top_ground_z())
	var bot122: float = float(_combat.get_screen_bottom_ground_z())
	_check(_near(top122, -33.7688, 0.04) and _near(bot122, 10.0883, 0.04) and _near(float(cam.fov), 30.0, 0.01), "zoom122_ground_framing_matches_legacy_fixed_lens", "top=%.3f bottom=%.3f" % [top122, bot122])
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.4, 1.30, true)
	await process_frame
	var top130: float = float(_combat.get_screen_top_ground_z())
	var bot130: float = float(_combat.get_screen_bottom_ground_z())
	_check(_near(top130, -38.2995, 0.04) and _near(bot130, 11.1193, 0.04) and _near(float(cam.fov), 30.0, 0.01), "zoom130_ground_framing_matches_legacy_fixed_lens", "top=%.3f bottom=%.3f" % [top130, bot130])
	_check(cam.position.y > base_pose.y * 1.3, "zoom_pulls_telephoto_camera_further_back", "y=%.2f" % cam.position.y)

	# Perspective falloff check at base framing: same object at near vs far z.
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH), 1.0, true)
	await process_frame
	var near_w: float = _sprite_px_width(5.5)
	var far_w: float = _sprite_px_width(-19.0)
	var ratio: float = near_w / maxf(far_w, 0.001)
	# Legacy 52° lens produced ~2.18x between these depths; telephoto targets ~1.5x.
	_check(ratio > 1.15 and ratio < 1.68, "near_far_size_falloff_weakened", "near=%.2fpx far=%.2fpx ratio=%.3f (legacy≈2.18)" % [near_w, far_w, ratio])
	# Horizontal symmetric markers at the same z must project identically in size.
	var left_w: float = absf(cam.unproject_position(Vector3(-6.0, 1.2, -4.0)).x - cam.unproject_position(Vector3(-4.0, 1.2, -4.0)).x)
	var right_w: float = absf(cam.unproject_position(Vector3(4.0, 1.2, -4.0)).x - cam.unproject_position(Vector3(6.0, 1.2, -4.0)).x)
	_check(_near(left_w, right_w, 0.1), "left_right_scale_remains_symmetric", "L=%.2f R=%.2f" % [left_w, right_w])

	# Pressure tilt still moves the top edge and keeps the fixed telephoto lens.
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.4, 1.30, true)
	_combat.set_pressure_feedback(1.0, true)
	_combat._update_camera(2.0)
	await process_frame
	var top_p: float = float(_combat.get_screen_top_ground_z())
	var bot_p: float = float(_combat.get_screen_bottom_ground_z())
	_check(top_p < top130 - 0.02 and bot_p > 12.8 and bot_p < 13.3 and _near(float(cam.fov), 30.0, 0.01), "pressure_updates_framing_with_fixed_telephoto_lens", "top=%.3f bottom=%.3f" % [top_p, bot_p])

	# Fog density / shadow range are compensated for the longer camera distance.
	var env: Environment = _combat.get_node("WorldEnvironment").environment
	var sun: DirectionalLight3D = _combat.get_node("DirectionalLight3D")
	_check(float(env.fog_density) < 0.0045 and float(sun.directional_shadow_max_distance) >= 125.0 and cam.far >= 220.0, "fog_shadow_far_compensated", "fog=%.5f shadow_far=%.0f cam_far=%.0f" % [env.fog_density, sun.directional_shadow_max_distance, cam.far])

	print("TELEPHOTO_CAMERA_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
