class_name CRTOverlay
extends ColorRect

## Drop-in CRT post-process overlay for Godot 4.
## Attach to a full-rect ColorRect sitting above your UI/game nodes.

const SHADER_PATH := "res://addons/dos_crt_terminal/crt_terminal.gdshader"

const CRT_STRENGTHS := [0.6, 1.0, 1.35]
const CRT_LEVEL_NAMES := ["LOW", "MID", "HIGH"]

const GLOW_STRENGTHS := [0.0, 0.4, 0.7, 1.0]
const GLOW_LEVEL_NAMES := ["OFF", "LOW", "MID", "HIGH"]

const NOISE_LEVELS := [0.0, 0.035, 0.085]
const NOISE_LEVEL_NAMES := ["OFF", "LOW", "HIGH"]

var time_passed: float = 0.0
var glow_level: int = 3
var phosphor_on: bool = true
var crt_level: int = 1
var noise_level: int = 0
var phosphor_tint: Color = Color(0.0, 1.0, 0.25, 1.0)

var _glitch_value: float = 0.0
var _glitch_decay: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0, 0, 0, 0)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = load(SHADER_PATH)
	material = shader_material
	apply_settings()

func _process(delta: float) -> void:
	time_passed += delta
	if material == null:
		return
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("time", time_passed)
	if _glitch_value > 0.0:
		_glitch_value = maxf(0.0, _glitch_value - _glitch_decay * delta)
		mat.set_shader_parameter("glitch_strength", _glitch_value)

func set_crt_enabled(enabled: bool) -> void:
	visible = enabled

func set_glow_level(level: int) -> void:
	glow_level = clampi(level, 0, GLOW_STRENGTHS.size() - 1)
	apply_settings()

func set_phosphor(on: bool) -> void:
	phosphor_on = on
	apply_settings()

func set_crt_level(level: int) -> void:
	crt_level = clampi(level, 0, CRT_STRENGTHS.size() - 1)
	apply_settings()

func set_noise_level(level: int) -> void:
	noise_level = clampi(level, 0, NOISE_LEVELS.size() - 1)
	apply_settings()

func set_phosphor_tint(tint: Color) -> void:
	phosphor_tint = tint
	apply_settings()

func trigger_glitch(intensity: float = 0.55, duration: float = 0.22) -> void:
	_glitch_value = clampf(intensity, 0.0, 1.0)
	_glitch_decay = _glitch_value / maxf(duration, 0.02)
	if material != null:
		(material as ShaderMaterial).set_shader_parameter("glitch_strength", _glitch_value)

func apply_settings() -> void:
	if material == null:
		return
	var mat := material as ShaderMaterial
	var strength: float = CRT_STRENGTHS[crt_level]
	mat.set_shader_parameter("glow_enabled", glow_level > 0)
	mat.set_shader_parameter("glow_strength", GLOW_STRENGTHS[glow_level])
	mat.set_shader_parameter("phosphor_enabled", phosphor_on)
	mat.set_shader_parameter("barrel_strength", 0.05 * strength)
	mat.set_shader_parameter("scanline_intensity", 0.52 * minf(strength, 1.15))
	mat.set_shader_parameter("breathing", 0.012 * strength)
	mat.set_shader_parameter("flicker_intensity", 0.012 * minf(strength, 1.1))
	mat.set_shader_parameter("noise_strength", NOISE_LEVELS[noise_level])
	mat.set_shader_parameter("phosphor_tint", Vector3(phosphor_tint.r, phosphor_tint.g, phosphor_tint.b))
