class_name PCSpeaker
extends Node

## Pure-code square-wave PC speaker synthesizer for Godot 4.
## Generates all AudioStreamWAV clips in memory (zero external audio files, zero disk writes).

const SAMPLE_RATE := 22050

var volume_percent: int = 70

var _sfx_player: AudioStreamPlayer
var _tick_player: AudioStreamPlayer
var _hum_player: AudioStreamPlayer

var _stream_move: AudioStreamWAV
var _stream_confirm: AudioStreamWAV
var _stream_back: AudioStreamWAV
var _stream_error: AudioStreamWAV
var _stream_tick: AudioStreamWAV
var _stream_boot_done: AudioStreamWAV
var _stream_hum: AudioStreamWAV

var _last_tick_ms: int = 0

func _ready() -> void:
	_sfx_player = _make_player("SFXPlayer")
	_tick_player = _make_player("TickPlayer")
	_hum_player = _make_player("HumPlayer")

	_stream_move = _build_stream([[950.0, 0.045]], 7000.0)
	_stream_confirm = _build_stream([[700.0, 0.05], [1200.0, 0.06]], 7000.0)
	_stream_back = _build_stream([[400.0, 0.075]], 7000.0)
	_stream_error = _build_stream([[175.0, 0.18]], 7200.0)
	_stream_tick = _build_stream([[1320.0, 0.014]], 2600.0)
	_stream_boot_done = _build_stream([
		[520.0, 0.08], [0.0, 0.02],
		[660.0, 0.08], [0.0, 0.02],
		[840.0, 0.08], [0.0, 0.02],
		[1040.0, 0.15],
	], 6500.0)
	_stream_hum = _build_hum(4.2)

	set_volume_percent(volume_percent)

func _make_player(node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	add_child(p)
	return p

func _build_stream(segments: Array, amplitude: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	for seg in segments:
		var freq: float = seg[0]
		var dur: float = seg[1]
		var n := int(SAMPLE_RATE * dur)
		for i in n:
			var t := float(i) / SAMPLE_RATE
			var v := 0.0 if freq <= 0.0 else (1.0 if fmod(t * freq, 1.0) < 0.5 else -1.0)
			var attack := minf(1.0, t / 0.002)
			var release := minf(1.0, (dur - t) / 0.004)
			var sample := int(clampf(v * attack * release, -1.0, 1.0) * amplitude)
			data.append(sample & 0xFF)
			data.append((sample >> 8) & 0xFF)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _build_hum(dur: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * dur)
	var data := PackedByteArray()
	var phase := 0.0
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var frac := t / dur
		var f := 58.0 + frac * 310.0
		phase += f / SAMPLE_RATE
		var v := 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		var env := 0.03 + pow(frac, 1.4) * 0.72
		var sample := int(clampf(v * env, -1.0, 1.0) * 3200.0)
		data.append(sample & 0xFF)
		data.append((sample >> 8) & 0xFF)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func set_volume_percent(pct: int) -> void:
	volume_percent = clampi(pct, 0, 100)
	var db := -80.0 if volume_percent <= 0 else lerpf(-32.0, -8.0, float(volume_percent) / 100.0)
	var hum_db := -80.0 if volume_percent <= 0 else db - 10.0
	if _sfx_player:
		_sfx_player.volume_db = db
	if _tick_player:
		_tick_player.volume_db = db - 4.0
	if _hum_player:
		_hum_player.volume_db = hum_db

func play_move() -> void:
	_play(_sfx_player, _stream_move)

func play_confirm() -> void:
	_play(_sfx_player, _stream_confirm)

func play_back() -> void:
	_play(_sfx_player, _stream_back)

func play_error() -> void:
	_play(_sfx_player, _stream_error)

func play_boot_done() -> void:
	_play(_sfx_player, _stream_boot_done)

func play_key_tick(min_interval_ms: int = 38) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_tick_ms < min_interval_ms:
		return
	_last_tick_ms = now
	_play(_tick_player, _stream_tick)

func play_hum() -> void:
	_play(_hum_player, _stream_hum)

func stop_hum() -> void:
	if _hum_player and _hum_player.playing:
		_hum_player.stop()

func _play(player: AudioStreamPlayer, wav: AudioStreamWAV) -> void:
	if player == null or wav == null or volume_percent <= 0:
		return
	player.stream = wav
	player.play()
