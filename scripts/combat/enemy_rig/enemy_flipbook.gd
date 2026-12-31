extends Node
## Web flipbook player for enemies: plays the baked per-kind atlas
## (assets/monsters/flipbook/<kind>.png + <kind>.json, produced by
## tools/bake_enemy_flipbooks.gd). Drop-in replacement for the live Polygon2D
## rig visual on web: same update_anim/set_flash/set_accent/reset_state API
## enemy.gd drives, but zero per-enemy SubViewport render targets.
## enemy.gd owns sprite modulate (hit flash / windup glow), so set_flash and
## set_accent only record state here; boss phase communication on web comes
## from the phase glow sprite, base accent and core light.

const FLIP_ROOT := "res://assets/monsters/flipbook/"

var _sprite: Sprite3D = null
var _clips: Dictionary = {}
var _cell: int = 256
var _cols: int = 8
var _kind: String = ""
var _accent: Color = Color("#ffe35a")
var _clip: String = "idle"
var _clip_time: float = 0.0
var _last_t: float = -1.0
var _frame: int = -1
var _flash: float = 0.0
var _phase: int = 0


static func atlas_path_for(kind: String) -> String:
	return FLIP_ROOT + kind + ".png"


func build(opts: Dictionary = {}, _render_scale: float = 1.0) -> void:
	_kind = str(opts.get("kind", ""))
	_accent = opts.get("accent_color", _accent)


func setup_sprite(sprite: Sprite3D) -> bool:
	_sprite = sprite
	var mpath: String = FLIP_ROOT + _kind + ".json"
	if not FileAccess.file_exists(mpath):
		push_warning("EnemyFlipbook: missing manifest %s" % mpath)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(mpath))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("EnemyFlipbook: bad manifest %s" % mpath)
		return false
	var manifest: Dictionary = parsed
	_clips = manifest.get("clips", {})
	_cell = int(manifest.get("cell", 256))
	_cols = maxi(1, int(manifest.get("cols", 8)))
	var tex: Texture2D = load(FLIP_ROOT + _kind + ".png") as Texture2D
	if tex == null:
		push_warning("EnemyFlipbook: missing atlas for %s" % _kind)
		return false
	_sprite.texture = tex
	_sprite.region_enabled = true
	_frame = -1
	_apply_frame(_clip_start("idle"))
	return true


func _clip_start(clip_name: String) -> int:
	var c: Dictionary = _clips.get(clip_name, {})
	return int(c.get("start", 0))


func update_anim(t: float, moving: float, speed_mult: float, windup_w: float, lunge_w: float, hit_punch: float, spawn_w: float, dead_flag: bool = false) -> void:
	if _sprite == null or _clips.is_empty():
		return
	var dt: float = 0.0
	if _last_t >= 0.0:
		dt = clampf(t - _last_t, 0.0, 0.1)
	_last_t = t
	var desired: String = "idle"
	if dead_flag:
		desired = "death"
	elif spawn_w < 0.999:
		desired = "spawn"
	elif windup_w > 0.03:
		desired = "windup"
	elif lunge_w > 0.05:
		desired = "lunge"
	elif hit_punch > 0.45:
		desired = "hit"
	elif moving > 0.12:
		desired = "walk"
	if desired != _clip:
		_clip = desired
		_clip_time = 0.0
	else:
		_clip_time += dt
	var clip: Dictionary = _clips.get(_clip, {})
	if clip.is_empty():
		return
	var count: int = maxi(1, int(clip.get("count", 1)))
	var fps: float = maxf(1.0, float(clip.get("fps", 12.0)))
	var start: int = int(clip.get("start", 0))
	var local: int = 0
	match _clip:
		"spawn":
			local = int(round(clampf(spawn_w, 0.0, 1.0) * float(count - 1)))
		"windup":
			local = int(round(clampf(windup_w, 0.0, 1.0) * float(count - 1)))
		"lunge":
			local = int(round(clampf(lunge_w, 0.0, 1.0) * float(count - 1)))
		"hit":
			local = clampi(int(round((1.0 - clampf(hit_punch, 0.0, 1.0)) * float(count - 1))), 0, count - 1)
		"death":
			local = mini(int(_clip_time * fps), count - 1)
		"walk":
			local = int(_clip_time * fps * maxf(0.35, speed_mult)) % count
		_:
			local = int(_clip_time * fps) % count
	_apply_frame(start + local)


func _apply_frame(idx: int) -> void:
	if idx == _frame or _sprite == null:
		return
	_frame = idx
	var col: int = idx % _cols
	var row: int = idx / _cols
	_sprite.region_rect = Rect2(col * _cell, row * _cell, _cell, _cell)


func set_flash(amount: float) -> void:
	_flash = clampf(amount, 0.0, 1.0)
	# enemy.gd drives the sprite modulate flash/brightness itself; nothing to do.


func set_accent(col: Color) -> void:
	_accent = col
	# Baked palette is fixed; boss phase shows via glow sprite + base + core light.


func set_phase(p: int) -> void:
	_phase = p


func reset_state() -> void:
	_flash = 0.0
	_clip = "idle"
	_clip_time = 0.0
	_last_t = -1.0
	_frame = -1
	if _sprite != null and _clips.has("idle"):
		_apply_frame(_clip_start("idle"))
