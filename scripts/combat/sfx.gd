extends Node
## Tiny procedural chiptune SFX bank. Every sound is synthesized to 16-bit PCM at runtime,
## so the project needs no downloaded audio files (and still exports cleanly to Web).

const SAMPLE_RATE := 22050
const POOL_SIZE := 12

var _bank: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1337
	_build_bank()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.name = "SfxPlayer%d" % i
		p.volume_db = -5.0
		add_child(p)
		_players.append(p)


func play(event_name: String, pitch: float = 1.0) -> void:
	if not _bank.has(event_name) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _bank[event_name]
	p.pitch_scale = clampf(pitch * _rng.randf_range(0.97, 1.03), 0.45, 2.2)
	p.play()


## One oscillator/noise voice. Returns mono float samples in [-1, 1].
func _tone(dur: float, f0: float, f1: float, wave: String, vol: float, noise: float = 0.0, attack: float = 0.004, curve: float = 1.6, vibrato: float = 0.0) -> PackedFloat32Array:
	var n: int = max(1, int(SAMPLE_RATE * dur))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	var attack_n: float = max(1.0, attack * SAMPLE_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 31.0 + f1 * 17.0 + dur * 1000.0) + 7
	for i in n:
		var t: float = float(i) / float(max(1, n - 1))
		var f: float = lerpf(f0, f1, pow(t, 0.8))
		if vibrato > 0.0:
			f *= 1.0 + sin(float(i) * 0.0019) * vibrato
		phase += f / float(SAMPLE_RATE)
		var p: float = fposmod(phase, 1.0)
		var s: float = 0.0
		match wave:
			"square":
				s = 1.0 if p < 0.5 else -1.0
			"sine":
				s = sin(p * TAU)
			"tri":
				s = 4.0 * absf(p - 0.5) - 1.0
			"saw":
				s = 2.0 * p - 1.0
			_:
				s = sin(p * TAU)
		if noise > 0.0:
			s = s * (1.0 - noise) + rng.randf_range(-1.0, 1.0) * noise
		var env: float = minf(1.0, float(i) / attack_n) * pow(1.0 - t, curve)
		out[i] = clampf(s * env * vol, -1.0, 1.0)
	return out


func _seq(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part in parts:
		out.append_array(part)
	return out


func _mix(parts: Array) -> PackedFloat32Array:
	var total: int = 0
	for part in parts:
		total = max(total, part.size())
	var out := PackedFloat32Array()
	out.resize(total)
	for part in parts:
		for i in part.size():
			out[i] = clampf(out[i] + part[i], -1.0, 1.0)
	return out


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = SAMPLE_RATE
	s.stereo = false
	s.data = bytes
	return s


func _build_bank() -> void:
	_bank["hit"] = _wav(_tone(0.075, 660.0, 310.0, "square", 0.24, 0.22, 0.002, 1.4))
	_bank["bounce"] = _wav(_tone(0.045, 820.0, 540.0, "tri", 0.17, 0.1, 0.002, 1.5))
	_bank["launch"] = _wav(_tone(0.11, 300.0, 700.0, "sine", 0.14, 0.25, 0.002, 1.3))
	_bank["catch"] = _wav(_seq([
		_tone(0.06, 660.0, 660.0, "tri", 0.22, 0.0, 0.002, 0.8),
		_tone(0.11, 990.0, 1320.0, "tri", 0.22, 0.0, 0.002, 1.3),
	]))
	_bank["miss"] = _wav(_tone(0.14, 300.0, 150.0, "square", 0.15, 0.08, 0.003, 1.5))
	_bank["ball_lost"] = _wav(_tone(0.22, 310.0, 85.0, "saw", 0.16, 0.2, 0.003, 1.6))
	_bank["windup"] = _wav(_tone(0.12, 170.0, 360.0, "square", 0.11, 0.08, 0.004, 1.0))
	_bank["hurt"] = _wav(_mix([
		_tone(0.28, 200.0, 68.0, "saw", 0.3, 0.3, 0.002, 1.5),
		_tone(0.1, 90.0, 45.0, "square", 0.22, 0.0, 0.002, 1.0),
	]))
	_bank["kill"] = _wav(_tone(0.13, 560.0, 170.0, "square", 0.21, 0.32, 0.002, 1.4))
	_bank["kill_big"] = _wav(_mix([
		_tone(0.34, 210.0, 55.0, "saw", 0.3, 0.42, 0.003, 1.6),
		_tone(0.12, 640.0, 240.0, "square", 0.16, 0.2, 0.002, 1.3),
	]))
	_bank["boss_roar"] = _wav(_mix([
		_tone(0.85, 120.0, 42.0, "saw", 0.34, 0.28, 0.02, 1.3, 0.08),
		_tone(0.7, 62.0, 30.0, "square", 0.2, 0.2, 0.03, 1.5),
	]))
	_bank["boss_down"] = _wav(_mix([
		_tone(0.95, 190.0, 32.0, "saw", 0.36, 0.4, 0.005, 1.35),
		_tone(0.65, 520.0, 80.0, "square", 0.14, 0.25, 0.004, 1.4),
	]))
	_bank["segment_start"] = _wav(_seq([
		_tone(0.16, 110.0, 110.0, "square", 0.19, 0.05, 0.008, 0.9, 0.02),
		_tone(0.28, 146.8, 146.8, "square", 0.19, 0.05, 0.008, 1.2, 0.03),
	]))
	_bank["boss_warning"] = _wav(_seq([
		_tone(0.2, 392.0, 392.0, "square", 0.16, 0.06, 0.005, 1.0),
		_tone(0.24, 311.0, 311.0, "square", 0.18, 0.08, 0.005, 1.2),
		_tone(0.24, 233.0, 233.0, "square", 0.2, 0.1, 0.005, 1.3),
	]))
	_bank["arena_expand"] = _wav(_seq([
		_tone(0.12, 293.7, 293.7, "tri", 0.17, 0.0, 0.003, 0.8),
		_tone(0.12, 392.0, 392.0, "tri", 0.18, 0.0, 0.003, 0.8),
		_tone(0.28, 587.3, 880.0, "tri", 0.2, 0.0, 0.003, 1.3),
	]))
	_bank["victory"] = _wav(_mix([
		_seq([
			_tone(0.14, 523.25, 523.25, "tri", 0.2, 0.0, 0.004, 0.7),
			_tone(0.14, 659.25, 659.25, "tri", 0.2, 0.0, 0.004, 0.7),
			_tone(0.14, 783.99, 783.99, "tri", 0.2, 0.0, 0.004, 0.7),
			_tone(0.45, 1046.5, 1046.5, "tri", 0.24, 0.0, 0.004, 1.9, 0.03),
		]),
		_seq([
			_tone(0.14, 130.8, 130.8, "square", 0.1, 0.0, 0.004, 0.7),
			_tone(0.14, 164.8, 164.8, "square", 0.1, 0.0, 0.004, 0.7),
			_tone(0.14, 196.0, 196.0, "square", 0.1, 0.0, 0.004, 0.7),
			_tone(0.45, 261.6, 261.6, "square", 0.12, 0.0, 0.004, 1.9, 0.02),
		]),
	]))
	_bank["game_over"] = _wav(_mix([
		_seq([
			_tone(0.22, 392.0, 392.0, "saw", 0.16, 0.04, 0.006, 1.0),
			_tone(0.22, 329.6, 329.6, "saw", 0.16, 0.04, 0.006, 1.0),
			_tone(0.22, 261.6, 261.6, "saw", 0.16, 0.04, 0.006, 1.0),
			_tone(0.55, 196.0, 130.8, "saw", 0.2, 0.05, 0.006, 1.8),
		]),
		_tone(1.15, 65.4, 65.4, "square", 0.1, 0.02, 0.05, 1.3, 0.03),
	]))
	_bank["nova"] = _wav(_mix([
		_tone(0.5, 900.0, 160.0, "sine", 0.3, 0.72, 0.01, 1.5),
		_tone(0.42, 180.0, 760.0, "square", 0.17, 0.1, 0.004, 1.2, 0.03),
		_tone(0.35, 880.0, 880.0, "tri", 0.12, 0.0, 0.05, 2.0, 0.04),
	]))
	_bank["spawn"] = _wav(_tone(0.1, 170.0, 90.0, "sine", 0.11, 0.15, 0.004, 1.4))
	_bank["xp"] = _wav(_tone(0.055, 880.0, 1320.0, "tri", 0.13, 0.0, 0.002, 1.6))
	_bank["levelup"] = _wav(_seq([
		_tone(0.11, 523.25, 523.25, "tri", 0.2, 0.0, 0.004, 0.8),
		_tone(0.11, 659.25, 659.25, "tri", 0.21, 0.0, 0.004, 0.8),
		_tone(0.11, 783.99, 783.99, "tri", 0.22, 0.0, 0.004, 0.8),
		_tone(0.34, 1046.5, 1046.5, "tri", 0.25, 0.0, 0.004, 2.0, 0.035),
	]))
	_bank["upgrade"] = _wav(_seq([
		_tone(0.09, 659.25, 659.25, "square", 0.14, 0.02, 0.003, 0.9),
		_tone(0.22, 987.77, 1318.5, "tri", 0.23, 0.0, 0.003, 1.7),
	]))
	_bank["select"] = _wav(_tone(0.075, 520.0, 780.0, "tri", 0.16, 0.02, 0.002, 1.4))
	_bank["enemy_shot"] = _wav(_seq([
		_tone(0.07, 840.0, 420.0, "square", 0.16, 0.18, 0.002, 1.5),
		_tone(0.05, 1260.0, 620.0, "tri", 0.12, 0.08, 0.002, 1.6),
	]))
	_bank["split"] = _wav(_mix([
		_tone(0.16, 420.0, 180.0, "sine", 0.2, 0.35, 0.004, 1.4),
		_tone(0.12, 660.0, 990.0, "tri", 0.14, 0.1, 0.003, 1.5),
	]))
	_bank["deny"] = _wav(_tone(0.12, 190.0, 120.0, "square", 0.12, 0.06, 0.003, 1.4))
	# Phase 5: pickup / meta shop jingles (all synthesized here, no audio assets)
	_bank["gold"] = _wav(_seq([
		_tone(0.045, 1174.7, 1174.7, "square", 0.12, 0.02, 0.002, 0.8),
		_tone(0.085, 1568.0, 1760.0, "tri", 0.2, 0.0, 0.002, 1.5),
	]))
	_bank["material"] = _wav(_seq([
		_tone(0.06, 880.0, 1174.7, "tri", 0.17, 0.0, 0.002, 1.0),
		_tone(0.06, 1318.5, 1318.5, "tri", 0.19, 0.0, 0.002, 1.0),
		_tone(0.16, 1760.0, 1975.5, "tri", 0.2, 0.0, 0.003, 1.8, 0.04),
	]))
	_bank["heal"] = _wav(_seq([
		_tone(0.1, 523.25, 664.0, "sine", 0.2, 0.0, 0.006, 0.9),
		_tone(0.1, 664.0, 830.6, "sine", 0.2, 0.0, 0.006, 0.9),
		_tone(0.2, 830.6, 1046.5, "tri", 0.2, 0.0, 0.006, 1.7, 0.03),
	]))
	_bank["buy"] = _wav(_seq([
		_tone(0.08, 392.0, 523.25, "square", 0.15, 0.03, 0.003, 0.9),
		_tone(0.09, 659.25, 659.25, "tri", 0.21, 0.0, 0.003, 0.9),
		_tone(0.2, 880.0, 1046.5, "tri", 0.23, 0.0, 0.003, 1.7, 0.03),
	]))
