extends Node

## Short synthesized effects adapted from the original game's Web Audio
## sweeps. Build each mono sample once and reuse a small set of voices.
const RATE := 22050
const SWEEPS := {
	"tap": [["tone", 430, 730, 0.085, 0.19]],
	"torch": [["noise", 1800, 420, 0.23, 0.48], ["tone", 280, 790, 0.085, 0.055]],
	"launch": [["tone", 150, 580, 0.14, 0.18], ["noise", 1200, 3200, 0.13, 0.09]],
	"bomb": [["tone", 166, 39, 0.51, 0.46], ["noise", 3600, 130, 0.58, 0.86]],
	"slice": [["noise", 480, 3650, 0.26, 0.56], ["tone", 310, 820, 0.16, 0.05]],
	"return": [["noise", 3250, 430, 0.32, 0.56], ["tone", 830, 260, 0.21, 0.06]],
	"coin": [["tone", 980, 1950, 0.29, 0.15], ["tone", 1670, 3200, 0.15, 0.07]],
	"win": [["tone", 380, 72, 0.2, 0.3], ["noise", 3300, 550, 0.45, 0.54]]
}
var enabled := true
var _clips := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _last_torch := -1000
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 508
	for cue in SWEEPS:
		_clips[cue] = _sample(SWEEPS[cue])
	for i in 8:
		var player := AudioStreamPlayer.new()
		player.volume_db = -4.0
		add_child(player)
		_voices.append(player)

func _sample(sweeps: Array) -> AudioStreamWAV:
	var mix := PackedFloat32Array()
	for sweep in sweeps:
		var frames := int(RATE * sweep[3])
		if mix.size() < frames:
			mix.resize(frames)
		var phase := 0.0
		var filtered := 0.0
		var is_noise: bool = sweep[0] == "noise"
		for i in frames:
			var t := float(i) / frames
			var hz := float(sweep[1]) * pow(float(sweep[2]) / sweep[1], t)
			var envelope := minf(1.0, i / 105.0) * pow(1.0 - t, 3.0) * float(sweep[4])
			if is_noise:
				filtered += (_rng.randf_range(-1.0, 1.0) - filtered) * minf(TAU * hz / RATE, 1.0)
				mix[i] += filtered * envelope
			else:
				phase += TAU * hz / RATE
				mix[i] += sin(phase) * envelope
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(2 * i, int(32767.0 * clampf(mix[i], -1.0, 1.0)))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = bytes
	return clip

func mute(muted: bool) -> void:
	enabled = not muted
	if muted:
		for player in _voices:
			player.stop()

func play(cue: String) -> void:
	if not enabled or not _clips.has(cue):
		return
	if cue == "torch":
		var now := Time.get_ticks_msec()
		if now - _last_torch < 78:
			return
		_last_torch = now
	var player := _voices[_next]
	_next = (_next + 1) % _voices.size()
	player.stream = _clips[cue]
	player.pitch_scale = _rng.randf_range(0.93, 1.08)
	player.play()
