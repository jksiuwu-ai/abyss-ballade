extends SceneTree
## Gate test for the CC0-first asset policy:
## - tools/cc0/manifest.json lists only CC0-1.0 sources and every texture set / sprite pack
##   has a matching entry in assets/cc0/credits.json
## - every file under assets/cc0/ is credited with a sha256 that matches the file on disk
## - texture sets contain albedo + normal + roughness (+ optional ao/metalness) and resolve
##   in CC0Materials; the 7 floor theme sets + runner / apron / terrace sets exist
## - Kenney particle pack LICENSE.txt present + VFX alias files exist
## Usage: godot --headless --path . --script res://tools/test_cc0_credits.gd

const CC0 = preload("res://scripts/combat/cc0_materials.gd")

var _pass: int = 0
var _fail: int = 0


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, ((" | " + detail) if detail != "" else ""))
	else:
		_fail += 1
		print("FAIL ", label, ((" | " + detail) if detail != "" else ""))


func _sha256_file(path: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	while not f.eof_reached():
		var chunk: PackedByteArray = f.get_buffer(1 << 20)
		if chunk.size() > 0:
			ctx.update(chunk)
	f.close()
	return ctx.finish().hex_encode()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/cc0/manifest.json"))
	var credits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/cc0/credits.json"))
	_check(not manifest.is_empty() and not credits.is_empty(), "cc0_manifest_and_credits_parse")
	var tex_entries: Array = manifest.get("textures", [])
	var pack_entries: Array = manifest.get("sprite_packs", [])
	_check(tex_entries.size() >= 16 and pack_entries.size() >= 1, "cc0_manifest_has_texture_sets_and_vfx_pack", "%d sets / %d packs" % [tex_entries.size(), pack_entries.size()])
	var all_cc0 := true
	for e in tex_entries:
		if str(e.get("license", "")) != "CC0-1.0" or not str(e.get("page", "")).begins_with("https://ambientcg.com/"):
			all_cc0 = false
	for p in pack_entries:
		if str(p.get("license", "")) != "CC0-1.0" or not str(p.get("page", "")).begins_with("https://opengameart.org/"):
			all_cc0 = false
	_check(all_cc0, "manifest_entries_are_cc0_with_source_pages")

	# credits texture entries + files + hashes
	var credited_tex := {}
	for ce in credits.get("textures", []):
		credited_tex[str(ce.get("id", ""))] = ce
	var tex_ok := true
	var tex_detail := ""
	var hashed_files := {}
	for e in tex_entries:
		var aid: String = str(e["id"])
		var ce = credited_tex.get(aid, null)
		if ce == null or str(ce.get("license", "")) != "CC0-1.0" or str(ce.get("page", "")) != str(e["page"]):
			tex_ok = false
			tex_detail += "%s missing credit; " % aid
			continue
		var files: Dictionary = ce.get("files", {})
		for fname in files.keys():
			hashed_files["res://assets/cc0/textures/" + str(ce.get("id")) + "/" + str(fname)] = str((files[fname] as Dictionary).get("sha256", ""))
		for map_name in ["albedo.jpg", "normal.jpg", "roughness.jpg"]:
			if not files.has(map_name):
				tex_ok = false
				tex_detail += "%s/%s uncredited; " % [aid, map_name]
			elif not _check_texture_present(aid, map_name):
				tex_ok = false
				tex_detail += "%s/%s missing; " % [aid, map_name]
	_check(tex_ok, "all_cc0_texture_sets_have_albedo_normal_roughness_credited", tex_detail)
	# ambientCG CC0 sets: albedo/normal/roughness loader resolves for every set used by the scene.
	var set_ids := ["paving_138", "bricks_112a", "tiles_141", "paving_146", "paving_070", "paving_150", "paving_153", "tiles_140", "bricks_108a", "rock_060", "rock_058", "rock_051", "rock_030", "wood_096", "metal_048a", "metal_055a", "fabric_061", "ice_003"]
	var load_ok := true
	var load_detail := ""
	for sid in set_ids:
		for map_name in ["albedo", "normal", "roughness"]:
			var t: Texture2D = CC0.tex(str(sid), str(map_name))
			if t == null or t.get_width() < 512:
				load_ok = false
				load_detail += "%s/%s; " % [sid, map_name]
	_check(load_ok, "cc0_materials_resolves_all_scene_texture_sets", load_detail)
	_check(CC0.FLOOR_SETS.size() == 7 and CC0.has_cc0_textures(), "seven_floor_theme_sets_defined_and_available")

	# sprite pack credits + LICENSE
	var pack_ok := true
	var pack_detail := ""
	var credited_packs := {}
	for cp in credits.get("sprite_packs", []):
		credited_packs[str(cp.get("id", ""))] = cp
	for p in pack_entries:
		var pid: String = str(p["id"])
		var cp = credited_packs.get(pid, null)
		if cp == null or str(cp.get("license", "")) != "CC0-1.0":
			pack_ok = false
			pack_detail += "%s uncredited; " % pid
			continue
		var dest: String = str(cp.get("dest", ""))
		var files: Dictionary = cp.get("files", {})
		for fname in p.get("files", []):
			if not files.has(str(fname)):
				pack_ok = false
				pack_detail += "%s/%s uncredited; " % [pid, fname]
			hashed_files["res://" + dest + "/" + str(fname)] = str((files[str(fname)] as Dictionary).get("sha256", ""))
		if not files.has("LICENSE.txt"):
			pack_ok = false
			pack_detail += "%s LICENSE.txt uncredited; " % pid
		hashed_files["res://" + dest + "/LICENSE.txt"] = str((files["LICENSE.txt"] as Dictionary).get("sha256", ""))
	_check(pack_ok, "kenney_particle_pack_credits_and_license_present", pack_detail)
	var lic_txt: String = FileAccess.get_file_as_string("res://assets/cc0/vfx/kenney/LICENSE.txt")
	_check(lic_txt.to_lower().contains("cc0") or lic_txt.to_lower().contains("creative commons"), "kenney_license_file_is_cc0")

	# every file under assets/cc0 is credited and hashes match
	var disk_files: Array = []
	var stack: Array = ["res://assets/cc0"]
	while not stack.is_empty():
		var dir: String = str(stack.pop_back())
		var da := DirAccess.open(dir)
		if da == null:
			continue
		for d in da.get_directories():
			stack.append(dir + "/" + d)
		for f in da.get_files():
			if f.ends_with(".import") or f.ends_with(".uid") or f.begins_with("."):
				continue
			if dir == "res://assets/cc0" and f == "credits.json":
				continue
			disk_files.append(dir + "/" + f)
	var uncredited := []
	var hash_bad := []
	for fpath in disk_files:
		if not hashed_files.has(fpath):
			uncredited.append(fpath)
			continue
		var actual: String = _sha256_file(fpath)
		if actual != str(hashed_files[fpath]):
			hash_bad.append(fpath)
	_check(uncredited.is_empty(), "every_file_under_assets_cc0_is_credited", str(uncredited))
	_check(hash_bad.is_empty(), "credited_sha256_hashes_match_disk", str(hash_bad))
	_check(disk_files.size() >= 70, "cc0_asset_files_present_on_disk", str(disk_files.size()))

	# VFX aliases resolve to CC0 files
	var alias_ok := true
	for alias in CC0.VFX_ALIASES.keys():
		var t2: Texture2D = CC0.vfx_for_alias(str(alias))
		if t2 == null or not str(t2.resource_path).begins_with("res://assets/cc0/vfx/kenney/"):
			alias_ok = false
	_check(alias_ok and CC0.VFX_ALIASES.size() >= 8, "vfx_alias_map_resolves_to_cc0_kenney_sprites")

	print("CC0_CREDITS_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _check_texture_present(set_id: String, map_name: String) -> bool:
	return ResourceLoader.exists("res://assets/cc0/textures/" + set_id + "/" + map_name)


func _initialize() -> void:
	_run()
