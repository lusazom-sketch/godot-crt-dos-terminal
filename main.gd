extends Control

## Interactive showcase demo for Godot CRT DOS Terminal UI Kit.
## Clean standalone template with zero external copyrighted assets.

const FONT_PATH := "res://assets/fonts/fusion-pixel-12px-monospaced-zh_hans.ttf"
const SETTINGS_PATH := "user://terminal_settings.cfg"

const DISPLAY_MODES := ["CRT", "FLAT"]
const TYPEWRITER_MODES := ["OFF", "LINE", "CHAR"]
const GLOW_NAMES := ["OFF", "LOW", "MID", "HIGH"]
const CRT_NAMES := ["LOW", "MID", "HIGH"]
const NOISE_NAMES := ["OFF", "LOW", "HIGH"]

const MAIN_ITEMS := [
	"PLAY: TERMINAL PUZZLE",
	"RUN DIAGNOSTICS",
	"TELEMETRY DEMO",
	"UI SHOWCASE",
	"SETTINGS",
	"ABOUT / CREDITS",
	"EXIT",
]

const SETTINGS_ITEMS := [
	"LANGUAGE",
	"THEME",
	"DISPLAY",
	"CRT LEVEL",
	"GLOW",
	"PHOSPHOR",
	"NOISE",
	"TYPEWRITER",
	"SFX VOLUME",
	"BACK TO MAIN",
]

const BOOT_TOTAL := 4.2
const BOOT_CHECKS := [
	[0.65, "DISPLAY ADAPTER ........ "],
	[1.20, "CRT PHOSPHOR MATRIX .... "],
	[1.75, "PC SPEAKER SYNTH ....... "],
	[2.30, "INPUT CONTROLLER ....... "],
	[2.85, "PIXEL FONT CJK/CYR ..... "],
	[3.40, "TERMINAL KERNEL ........ "],
]

const TELEMETRY_SPEC := [
	["CPU LOAD", "%", 18.0, 74.0, 4.5, 100.0],
	["MEMORY", "%", 36.0, 78.0, 2.5, 100.0],
	["BUS VOLT", "V", 11.7, 12.3, 0.08, 15.0],
	["CRT TEMP", "C", 32.0, 51.0, 1.8, 70.0],
	["I/O SYNC", "%", 14.0, 88.0, 6.0, 100.0],
]

const LOG_VERBS := ["INIT", "SYNC", "SCAN", "POLL", "CHK", "HASH", "DUMP", "LOCK", "TRIM", "LOAD"]
const LOG_NOUNS := ["SCANLINE", "PHOSPHOR", "BUFFER", "FONT_MAP", "AUDIO_IQ", "PORT_0X3", "TIMER_0", "MEM_640K", "CRT_SYNC", "BUS_CLK"]

@onready var background: ColorRect = $Background
@onready var output_text: RichTextLabel = $OutputText
@onready var terminal_panel: DOSTerminalPanel = $TerminalPanel
@onready var side_title: Label = $SideTitle
@onready var side_log: RichTextLabel = $SideLog
@onready var footer: Label = $Footer
@onready var speaker: PCSpeaker = $PCSpeaker
@onready var crt: CRTOverlay = $CRTOverlay

# Persistent settings
var lang_index: int = 0
var theme_index: int = 0
var display_mode: int = 0
var crt_level: int = 1
var glow_level: int = 3
var phosphor_on: bool = true
var noise_level: int = 0
var typewriter_mode: int = 1  # 0=OFF, 1=LINE, 2=CHAR
var sfx_volume: int = 70

# Runtime state
var screen: String = "boot"
var menu_index: int = 0
var settings_index: int = 0
var boot_time: float = 0.0
var _last_boot_step: int = -1
var _exit_started: bool = false

# Telemetry & scrolling monitor
var telemetry_vals: Array[float] = []
var telemetry_timer: float = 0.0
var _log_lines: Array[String] = []
var _log_offset: float = 0.0
var _log_last_idx: int = -1

# Typewriter state (supports LINE and CHAR, BBCode-safe)
var _tw_active: bool = false
var _tw_lines: PackedStringArray = PackedStringArray()
var _tw_plain_full: String = ""
var _tw_line_idx: int = 0
var _tw_char_idx: int = 0
var _tw_timer: float = 0.0
var _last_screen: String = ""

# Virtual DOS shell reference (owned by drop-in DOSTerminalPanel!)
var shell: DOSShell

func _ready() -> void:
	randomize()
	_load_settings()
	_setup_fonts()
	_init_telemetry()
	_build_side_log()

	output_text.meta_clicked.connect(_on_meta_clicked)
	output_text.meta_hover_started.connect(_on_meta_hover)
	shell = terminal_panel.shell
	terminal_panel.theme_requested.connect(_on_shell_theme)
	terminal_panel.glitch_requested.connect(_on_shell_glitch)
	terminal_panel.beep_requested.connect(_on_shell_beep)
	terminal_panel.exit_requested.connect(_on_shell_exit)
	terminal_panel.key_tick.connect(func() -> void: speaker.play_key_tick(30))
	terminal_panel.idle_hint_triggered.connect(func() -> void:
		speaker.play_key_tick(0)
		_refresh_side_log(true)
	)
	terminal_panel.command_executed.connect(func(_cmd: String, _ok: bool) -> void:
		speaker.play_confirm()
		if screen == "shell":
			_refresh_side_log(true)
	)
	_init_shell_puzzle()
	_apply_audio()
	_apply_theme()
	_apply_crt()

	speaker.play_hum()
	_render()

# ==== Settings Persistence ====

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	lang_index = wrapi(int(cfg.get_value("terminal", "lang_index", lang_index)), 0, TerminalI18N.count())
	theme_index = wrapi(int(cfg.get_value("terminal", "theme_index", theme_index)), 0, TerminalTheme.count())
	display_mode = clampi(int(cfg.get_value("terminal", "display_mode", display_mode)), 0, DISPLAY_MODES.size() - 1)
	crt_level = clampi(int(cfg.get_value("terminal", "crt_level", crt_level)), 0, CRT_NAMES.size() - 1)
	glow_level = clampi(int(cfg.get_value("terminal", "glow_level", glow_level)), 0, GLOW_NAMES.size() - 1)
	phosphor_on = bool(cfg.get_value("terminal", "phosphor_on", phosphor_on))
	noise_level = clampi(int(cfg.get_value("terminal", "noise_level", noise_level)), 0, NOISE_NAMES.size() - 1)
	typewriter_mode = clampi(int(cfg.get_value("terminal", "typewriter_mode", typewriter_mode)), 0, TYPEWRITER_MODES.size() - 1)
	sfx_volume = clampi(int(cfg.get_value("terminal", "sfx_volume", sfx_volume)), 0, 100)

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("terminal", "lang_index", lang_index)
	cfg.set_value("terminal", "theme_index", theme_index)
	cfg.set_value("terminal", "display_mode", display_mode)
	cfg.set_value("terminal", "crt_level", crt_level)
	cfg.set_value("terminal", "glow_level", glow_level)
	cfg.set_value("terminal", "phosphor_on", phosphor_on)
	cfg.set_value("terminal", "noise_level", noise_level)
	cfg.set_value("terminal", "typewriter_mode", typewriter_mode)
	cfg.set_value("terminal", "sfx_volume", sfx_volume)
	cfg.save(SETTINGS_PATH)

# ==== Visual / Audio Setup ====

func _setup_fonts() -> void:
	var font := load(FONT_PATH) as FontFile
	if font != null:
		font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		font.hinting = TextServer.HINTING_NONE
		font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		font.oversampling = 1.0
		var fallback := SystemFont.new()
		fallback.font_names = PackedStringArray(["Consolas", "SimSun", "Microsoft YaHei"])
		fallback.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		font.fallbacks = [fallback]

		for key in ["normal_font", "bold_font", "mono_font"]:
			output_text.add_theme_font_override(key, font)
			side_log.add_theme_font_override(key, font)
		terminal_panel.set_terminal_font(font)
		side_title.add_theme_font_override("font", font)
		footer.add_theme_font_override("font", font)

	for key in ["normal_font_size", "bold_font_size", "mono_font_size"]:
		output_text.add_theme_font_size_override(key, 24)
		side_log.add_theme_font_size_override(key, 16)
	side_title.add_theme_font_size_override("font_size", 18)
	footer.add_theme_font_size_override("font_size", 18)

func _lang() -> Dictionary:
	return TerminalI18N.pack(lang_index)

func _theme() -> Dictionary:
	return TerminalTheme.get_preset(theme_index)

func _apply_theme() -> void:
	var t := _theme()
	background.color = Color.html(t["bg"])
	output_text.add_theme_color_override("default_color", Color.html(t["soft"]))
	side_title.add_theme_color_override("font_color", Color.html(t["soft"]))
	side_log.add_theme_color_override("default_color", Color.html(t["dim"]))
	footer.add_theme_color_override("font_color", Color.html(t["dim"]))
	if crt:
		crt.set_phosphor_tint(t["tint"])
	if terminal_panel:
		terminal_panel.apply_theme_index(theme_index)
		terminal_panel.header_lines = _make_header_lines(t, _lang())
		terminal_panel.refresh()
	_update_footer()
	_refresh_side_log(true)

func _apply_language() -> void:
	var tr := _lang()
	side_title.text = tr["side_title"]
	shell.update_filesystem(_build_puzzle_fs(tr))
	if terminal_panel:
		terminal_panel.header_lines = _make_header_lines(_theme(), tr)
		terminal_panel.refresh()
	_update_footer()
	_refresh_side_log(true)

func _apply_crt() -> void:
	if crt == null:
		return
	crt.set_crt_enabled(display_mode == 0)
	crt.set_crt_level(crt_level)
	crt.set_glow_level(glow_level)
	crt.set_phosphor(phosphor_on)
	crt.set_noise_level(noise_level)

func _apply_audio() -> void:
	if speaker:
		speaker.set_volume_percent(sfx_volume)

func _update_footer() -> void:
	var t := _theme()
	var tr := _lang()
	side_title.text = tr["side_title"]
	if screen == "shell":
		footer.text = tr["footer_shell"]
	else:
		footer.text = tr["footer_menu"] % t["name"]

func _build_puzzle_fs(tr: Dictionary) -> Dictionary:
	return {
		"C:\\": {
			"dirs": ["MAIL", "LOGS", "SECURE", "STAFF"],
			"files": {
				"README.TXT": {"content": "\n".join(tr["fs_readme"])},
			},
		},
		"C:\\MAIL\\": {
			"dirs": [],
			"files": {
				"01_SHIFT.TXT": {"content": "\n".join(tr["fs_shift"])},
				"02_CAT.TXT": {"content": "\n".join(tr["fs_cat"])},
			},
		},
		"C:\\LOGS\\": {
			"dirs": [],
			"files": {
				"POWER.LOG": {"content": "\n".join(tr["fs_power"])},
			},
		},
		"C:\\SECURE\\": {
			"dirs": [],
			"files": {
				"KEYCARD.TXT": {
					"locked": true,
					"password": "09-NOV",
					"locked_hint": tr["fs_keycard_hint"],
					"content": "\n".join(tr["fs_keycard"]),
				},
			},
		},
		"C:\\STAFF\\": {
			"dirs": [],
			"files": {
				"NOTE.TXT": {"content": "\n".join(tr["fs_note"])},
			},
		},
	}

func _init_shell_puzzle() -> void:
	var tr := _lang()
	shell.setup_filesystem(_build_puzzle_fs(tr), "C:\\")

	shell.register_command("LANG", func(args: Array[String]) -> void:
		if args.is_empty():
			lang_index = wrapi(lang_index + 1, 0, TerminalI18N.count())
		else:
			var code := args[0].to_lower()
			var idx := TerminalI18N.LANG_CODES.find(code)
			if idx == -1:
				shell.add_line("Usage: LANG en | zh | ru")
				return
			lang_index = idx
		_apply_language()
		_save_settings()
		speaker.play_move()
		shell.add_line("Language: " + TerminalI18N.name_of(lang_index))
	)

	shell.register_command("HINT", func(_args: Array[String]) -> void:
		for hline in _get_contextual_hint():
			shell.add_line(hline)
	)
	shell.register_command("STATUS", func(_args: Array[String]) -> void:
		var l := _lang()
		var state: String = l["shell_disarmed"] if shell.solved else l["shell_armed"]
		var unlocked := shell.unlocked_files.size()
		shell.add_line("RELAY-09: %s | %s: %d/%d | %s: %d" % [
			state, l["shell_unlocked"], unlocked, shell.get_locked_total(), l["shell_cmds"], shell.commands_run
		])
	)
	shell.register_command("DISARM", func(args: Array[String]) -> void:
		if args.is_empty():
			shell.add_line("Usage: DISARM <code>")
			return
		if args[0].to_upper() == "KESTREL-42":
			shell.solved = true
			crt.trigger_glitch(0.55, 0.28)
			speaker.play_boot_done()
			shell.add_lines([
				"",
				"*** OVERRIDE ACCEPTED: KESTREL-42 ***",
				"DEADMAN SWITCH DISARMED. SIGNAL CLEAR.",
				"Cleared in %d commands. Nice work!" % shell.commands_run,
				"Type RESET to replay, or EXIT for menu.",
			])
		else:
			crt.trigger_glitch(0.45, 0.18)
			speaker.play_error()
			shell.add_line("[DENIED] Invalid code: " + args[0])
	)
	shell.register_command("RESET", func(_args: Array[String]) -> void:
		_init_shell_puzzle()
		terminal_panel.reset_hint()
		terminal_panel.refresh()
		speaker.play_confirm()
		_refresh_side_log(true)
	)

	shell.add_lines(tr["shell_intro"])

func _on_shell_theme(name: String) -> void:
	var lookup := {"green": 0, "amber": 1, "white": 2, "cyan": 3, "red": 4}
	if name == "next":
		_cycle_theme(1)
		shell.add_line("Theme switched to " + _theme()["name"])
	elif lookup.has(name):
		theme_index = lookup[name]
		_apply_theme()
		_save_settings()
		speaker.play_move()
		shell.add_line("Theme switched to " + _theme()["name"])
	else:
		shell.add_line("Themes: green | amber | white | cyan | red")

func _on_shell_glitch() -> void:
	crt.trigger_glitch(0.6, 0.22)
	speaker.play_error()

func _on_shell_beep() -> void:
	speaker.play_confirm()

func _on_shell_exit() -> void:
	_go_back()

# ==== Data Init ====

func _init_telemetry() -> void:
	telemetry_vals.clear()
	for spec in TELEMETRY_SPEC:
		telemetry_vals.append((float(spec[2]) + float(spec[3])) * 0.5)

func _build_side_log() -> void:
	_log_lines.clear()
	for i in 48:
		var verb: String = LOG_VERBS[randi() % LOG_VERBS.size()]
		var noun: String = LOG_NOUNS[randi() % LOG_NOUNS.size()]
		var addr := randi_range(0x10, 0xFF)
		_log_lines.append("%s %-8s [%02X]" % [verb, noun, addr])

# ==== Main Loop (dirty-checked redraw, no per-frame spam) ====

func _process(delta: float) -> void:
	if _tw_active:
		_tick_typewriter(delta)

	if screen == "boot":
		var prev := boot_time
		boot_time += delta
		for check in BOOT_CHECKS:
			var ts: float = check[0]
			if prev < ts and boot_time >= ts:
				speaker.play_move()
		var step := int(boot_time * 12.0)
		if step != _last_boot_step:
			_last_boot_step = step
			_render(true)
		if boot_time >= BOOT_TOTAL:
			_finish_boot()
		return

	if screen == "shell":
		return

	if screen == "telemetry" and not _tw_active:
		telemetry_timer += delta
		if telemetry_timer >= 0.45:
			telemetry_timer = 0.0
			for i in TELEMETRY_SPEC.size():
				var spec: Array = TELEMETRY_SPEC[i]
				var next := telemetry_vals[i] + randf_range(-float(spec[4]), float(spec[4]))
				telemetry_vals[i] = clampf(next, float(spec[2]), float(spec[3]))
			_render(true)

	if side_log.visible:
		_log_offset += 1.6 * delta
		if _log_offset >= _log_lines.size():
			_log_offset -= _log_lines.size()
		var idx := int(_log_offset)
		if idx != _log_last_idx:
			_log_last_idx = idx
			_refresh_side_log(false)

func _finish_boot() -> void:
	speaker.stop_hum()
	speaker.play_boot_done()
	crt.trigger_glitch(0.28, 0.16)
	boot_time = 0.0
	_last_boot_step = -1
	screen = "main"
	_render()

func _refresh_side_log(force: bool) -> void:
	if not side_log.visible and not force:
		return
	var t := _theme()
	var tr := _lang()
	if screen == "shell":
		var state_txt: String = tr["shell_disarmed"] if shell.solved else tr["shell_armed"]
		var state_col: String = t["primary"] if shell.solved else t["alert"]
		var s_out := PackedStringArray()
		s_out.append("[color=%s]RELAY-09: %s[/color]" % [state_col, state_txt])
		s_out.append("[color=%s]%s: %s[/color]" % [t["soft"], tr["shell_path"], shell.cwd])
		s_out.append("[color=%s]%s: %d / %d[/color]" % [t["soft"], tr["shell_unlocked"], shell.unlocked_files.size(), shell.get_locked_total()])
		s_out.append("[color=%s]%s: %d[/color]" % [t["dim"], tr["shell_cmds"], shell.commands_run])
		s_out.append("[color=%s]--------------------------[/color]" % t["muted"])
		s_out.append("[color=%s]%s[/color]" % [t["primary"], tr["shell_quick"]])
		s_out.append("[color=%s]  DIR / LS[/color]" % t["dim"])
		s_out.append("[color=%s]  CD <folder|..>[/color]" % t["dim"])
		s_out.append("[color=%s]  TYPE <file>[/color]" % t["dim"])
		s_out.append("[color=%s]  UNLOCK <f> <pw>[/color]" % t["dim"])
		s_out.append("[color=%s]  DISARM <code>[/color]" % t["dim"])
		s_out.append("[color=%s]  LANG en|zh|ru[/color]" % t["dim"])
		s_out.append("[color=%s]  HINT / RESET / EXIT[/color]" % t["dim"])
		if terminal_panel.hint_visible:
			s_out.append("")
			s_out.append("[color=%s]%s[/color]" % [t["alert"], tr["shell_hint_title"]])
			for hline in _get_contextual_hint():
				s_out.append("[color=%s]%s[/color]" % [t["primary"], hline])
		side_log.text = "\n".join(s_out)
		return
	var start := int(_log_offset)
	var out := PackedStringArray()
	out.append("[color=%s]CRT: %s · %s[/color]" % [t["primary"], DISPLAY_MODES[display_mode], CRT_NAMES[crt_level]])
	out.append("[color=%s]GLOW: %s · PHOS: %s[/color]" % [t["soft"], GLOW_NAMES[glow_level], "ON" if phosphor_on else "OFF"])
	out.append("[color=%s]THEME: %s[/color]" % [t["soft"], t["name"]])
	out.append("[color=%s]--------------------------[/color]" % t["muted"])
	for k in 14:
		var line := _log_lines[(start + k) % _log_lines.size()]
		var col: String = t["dim"] if k % 2 == 0 else t["muted"]
		out.append("[color=%s]%s[/color]" % [col, line])
	side_log.text = "\n".join(out)

# ==== Rendering ====

func _make_header_lines(t: Dictionary, tr: Dictionary) -> PackedStringArray:
	return PackedStringArray([
		"[color=%s]+============================================+[/color]" % t["primary"],
		"[color=%s]| %s |[/color]" % [t["primary"], _center_pad_display(tr["header"], 42)],
		"[color=%s]+============================================+[/color]" % t["primary"],
		"",
	])

func _render(instant: bool = false) -> void:
	var t := _theme()
	var tr := _lang()
	var show_side := (screen != "boot" and screen != "exit")
	side_title.visible = show_side
	side_log.visible = show_side
	_update_footer()

	if screen == "shell":
		output_text.visible = false
		terminal_panel.header_lines = _make_header_lines(t, tr)
		terminal_panel.active = true
		terminal_panel.refresh()
		_refresh_side_log(true)
		return

	output_text.visible = true
	terminal_panel.active = false

	var lines := _make_header_lines(t, tr)

	match screen:
		"boot":
			_render_boot(lines, t, tr)
		"main":
			_render_main(lines, t, tr)
		"telemetry":
			_render_telemetry(lines, t, tr)
		"showcase":
			_render_showcase(lines, t, tr)
		"settings":
			_render_settings(lines, t, tr)
		"about":
			_render_about(lines, t, tr)
		"exit":
			_render_exit(lines, t, tr)

	if show_side:
		_refresh_side_log(true)

	_commit_output(lines, instant)

func _get_contextual_hint() -> Array:
	var tr := _lang()
	if shell.solved:
		return tr["hint_solved"]
	if shell.is_file_unlocked("C:\\SECURE\\", "KEYCARD.TXT"):
		if not shell.read_files.has("C:\\SECURE\\KEYCARD.TXT"):
			return tr["hint_read_key"]
		return tr["hint_disarm"]
	var read_shift := shell.read_files.has("C:\\MAIL\\01_SHIFT.TXT")
	var read_power := shell.read_files.has("C:\\LOGS\\POWER.LOG")
	if shell.cwd == "C:\\MAIL\\" and not read_shift:
		return tr["hint_mail"]
	if shell.cwd == "C:\\LOGS\\" and not read_power:
		return tr["hint_logs"]
	if shell.cwd == "C:\\SECURE\\":
		return tr["hint_secure"]
	if not shell.read_files.has("C:\\README.TXT"):
		return tr["hint_readme"]
	if not read_shift:
		return tr["hint_go_mail"]
	if not read_power:
		return tr["hint_go_logs"]
	return tr["hint_go_unlock"]

func _render_boot(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["boot_title"]])
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["boot_sub"]])
	lines.append("")
	var mem_frac := clampf(boot_time / 1.1, 0.0, 1.0)
	var mem_k := int(mem_frac * 640.0)
	var mem_status := (" [color=%s]OK[/color]" % t["primary"]) if mem_frac >= 1.0 else ""
	lines.append(tr["boot_mem"] % [mem_k, mem_status])
	var checks: Array = tr["boot_checks"]
	for i in BOOT_CHECKS.size():
		if boot_time >= float(BOOT_CHECKS[i][0]):
			lines.append(str(checks[i]) + "[color=%s]OK[/color]" % t["primary"])
	lines.append("")
	var frac := clampf(boot_time / BOOT_TOTAL, 0.0, 1.0)
	lines.append("  " + _bar(frac, 26) + "  %3d%%" % int(frac * 100.0))
	lines.append("")
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["boot_skip"]])

func _render_main(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["main_title"]])
	lines.append("")
	var items: Array = tr["main_items"]
	for i in items.size():
		var active := (i == menu_index)
		var col: String = t["primary"] if active else t["dim"]
		var prefix := "▸ " if active else "  "
		lines.append("[url=main:%d][color=%s]%s%s[/color][/url]" % [i, col, prefix, items[i]])
	lines.append("")
	lines.append("[color=%s]----------------------------------------------[/color]" % t["muted"])
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["main_note_1"]])
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["main_note_2"]])
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["main_note_3"]])

func _render_telemetry(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["tele_title"]])
	lines.append("")
	for i in TELEMETRY_SPEC.size():
		var spec: Array = TELEMETRY_SPEC[i]
		var val: float = telemetry_vals[i]
		var frac := val / float(spec[5])
		var val_str := ("%.1f %s" % [val, spec[1]]) if spec[1] == "V" else ("%3d %s" % [int(val), spec[1]])
		lines.append("  [color=%s]%-10s[/color] %s  [color=%s]%s[/color]" % [
			t["soft"], spec[0], _bar(frac, 18), t["primary"], val_str
		])
	lines.append("")
	lines.append("%s[color=%s]%s[/color]" % [tr["tele_link"], t["primary"], tr["tele_ok"]])
	lines.append("%s[color=%s]%s[/color]" % [tr["tele_warn_lbl"], t["alert"], tr["tele_warn"]])
	lines.append("")
	lines.append("[url=back][color=%s]%s[/color][/url]" % [t["dim"], tr["back_btn"]])

func _render_showcase(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["show_title"]])
	lines.append("  +--------------+----------+--------+")
	lines.append("  | MODULE       | SIZE     | STATUS |")
	lines.append("  +--------------+----------+--------+")
	lines.append("  | CRT Shader   | ~170 loc | [color=%s]ACTIVE[/color] |" % t["primary"])
	lines.append("  | PC Speaker   | ~120 loc | [color=%s]SYNTH[/color]  |" % t["primary"])
	lines.append("  | DOS Shell    | ~230 loc | [color=%s]READY[/color]  |" % t["primary"])
	lines.append("  | i18n EN/ZH/R | 3 langs  | [color=%s]LIVE[/color]   |" % t["primary"])
	lines.append("  +--------------+----------+--------+")
	lines.append("")
	lines.append("  %s  %s  72%%" % [_pad_display(tr["show_storage"], 8), _bar(0.72, 14)])
	lines.append("  %s  %s  41%%" % [_pad_display(tr["show_uplink"], 8), _bar(0.41, 14)])
	lines.append("")
	lines.append("  [url=glitch][color=%s]%s[/color][/url]" % [t["alert"], tr["show_glitch"]])
	lines.append("  [url=theme][color=%s]%s[/color][/url]" % [t["primary"], tr["show_theme"] % t["name"]])
	lines.append("")
	lines.append("[url=back][color=%s]%s[/color][/url]" % [t["dim"], tr["back_btn"]])

func _render_settings(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["set_title"]])
	lines.append("")
	var labels: Dictionary = tr["set_labels"]
	for i in SETTINGS_ITEMS.size():
		var active := (i == settings_index)
		var col: String = t["primary"] if active else t["dim"]
		var prefix := "▸ " if active else "  "
		var item: String = SETTINGS_ITEMS[i]
		var label_txt: String = labels.get(item, item)
		var val := ""
		match item:
			"LANGUAGE":
				val = TerminalI18N.name_of(lang_index)
			"THEME":
				val = t["name"]
			"DISPLAY":
				val = DISPLAY_MODES[display_mode]
			"CRT LEVEL":
				val = CRT_NAMES[crt_level]
			"GLOW":
				val = GLOW_NAMES[glow_level]
			"PHOSPHOR":
				val = "ON" if phosphor_on else "OFF"
			"NOISE":
				val = NOISE_NAMES[noise_level]
			"TYPEWRITER":
				val = TYPEWRITER_MODES[typewriter_mode]
			"SFX VOLUME":
				val = "%d%%" % sfx_volume
		if val == "":
			lines.append("[url=set_back][color=%s]%s%s[/color][/url]" % [col, prefix, label_txt])
		else:
			var dec_lbl := "-" if item == "SFX VOLUME" else "<"
			var inc_lbl := "+" if item == "SFX VOLUME" else ">"
			var val_col: String = t["primary"] if active else t["soft"]
			var btn_col: String = t["primary"] if active else t["dim"]
			var padded_val := _center_pad(val, 10)
			lines.append(
				"[url=sel:%d][color=%s]%s%s ......[/color][/url] " % [i, col, prefix, _pad_display(label_txt, 14)]
				+ "[url=dec:%d][color=%s][%s][/color][/url]" % [i, btn_col, dec_lbl]
				+ "[color=%s] %s [/color]" % [val_col, padded_val]
				+ "[url=inc:%d][color=%s][%s][/color][/url]" % [i, btn_col, inc_lbl]
			)
	lines.append("")
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["set_help_1"]])
	lines.append("[color=%s]%s[/color]" % [t["dim"], tr["set_help_2"]])

func _display_width(s: String) -> int:
	var cells := 0
	for i in s.length():
		cells += 2 if s.unicode_at(i) > 0x2E7F else 1
	return cells

func _pad_display(s: String, target_cells: int) -> String:
	var diff := target_cells - _display_width(s)
	return s + (" ".repeat(diff) if diff > 0 else "")

func _center_pad_display(s: String, target_cells: int) -> String:
	var diff := target_cells - _display_width(s)
	if diff <= 0:
		return s
	var left := diff / 2
	var right := diff - left
	return " ".repeat(left) + s + " ".repeat(right)

func _render_about(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["about_title"]])
	lines.append("")
	for line in tr["about_lines"]:
		lines.append(str(line))
	lines.append("")
	lines.append("[url=back][color=%s]%s[/color][/url]" % [t["dim"], tr["back_btn"]])

func _render_exit(lines: PackedStringArray, t: Dictionary, tr: Dictionary) -> void:
	lines.append("[color=%s]%s[/color]" % [t["primary"], tr["exit_title"]])
	lines.append("")
	lines.append(tr["exit_1"])
	lines.append(tr["exit_2"])

func _center_pad(s: String, width: int) -> String:
	var diff := width - s.length()
	if diff <= 0:
		return s
	var left := diff / 2
	var right := diff - left
	return " ".repeat(left) + s + " ".repeat(right)

func _bar(frac: float, length: int) -> String:
	var filled := int(roundf(clampf(frac, 0.0, 1.0) * length))
	var s := "["
	for i in length:
		s += "█" if i < filled else "░"
	return s + "]"

# ==== Typewriter Output ====

func _commit_output(lines: PackedStringArray, instant: bool) -> void:
	var changed := (_last_screen != screen)
	_last_screen = screen

	if instant or not changed or typewriter_mode == 0 or screen == "boot" or screen == "shell":
		_tw_active = false
		output_text.visible_characters = -1
		output_text.text = "\n".join(lines)
		return

	if typewriter_mode == 1:
		# Line-by-line mode
		_tw_active = true
		_tw_lines = lines
		_tw_line_idx = 0
		_tw_timer = 0.0
		output_text.visible_characters = -1
		output_text.clear()
		_append_next_line()
	else:
		# Character-by-character mode (uses RichTextLabel.visible_characters so BBCode stays intact!)
		_tw_active = true
		_tw_plain_full = "\n".join(lines)
		output_text.text = _tw_plain_full
		_tw_char_idx = 0
		_tw_timer = 0.0
		output_text.visible_characters = 0

func _tick_typewriter(delta: float) -> void:
	_tw_timer += delta
	if typewriter_mode == 1:
		if _tw_timer >= 0.032:
			_tw_timer = 0.0
			_append_next_line()
	elif typewriter_mode == 2:
		if _tw_timer >= 0.011:
			_tw_timer = 0.0
			_tw_char_idx += 6
			output_text.visible_characters = _tw_char_idx
			speaker.play_key_tick(45)
			if _tw_char_idx >= output_text.get_total_character_count():
				output_text.visible_characters = -1
				_tw_active = false

func _append_next_line() -> void:
	if _tw_line_idx >= _tw_lines.size():
		_tw_active = false
		return
	output_text.append_text(_tw_lines[_tw_line_idx] + "\n")
	_tw_line_idx += 1
	if _tw_line_idx >= _tw_lines.size():
		_tw_active = false

func _skip_typewriter() -> void:
	if not _tw_active:
		return
	if typewriter_mode == 1:
		while _tw_line_idx < _tw_lines.size():
			output_text.append_text(_tw_lines[_tw_line_idx] + "\n")
			_tw_line_idx += 1
	else:
		output_text.visible_characters = -1
	_tw_active = false

# ==== Input Handling (Keyboard + Mouse) ====

func _input(event: InputEvent) -> void:
	if screen == "shell":
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	if _tw_active:
		_skip_typewriter()

	if screen == "boot":
		_finish_boot()
		return

	match event.keycode:
		KEY_T:
			_cycle_theme(1)
			return
		KEY_G:
			crt.trigger_glitch(0.65, 0.24)
			speaker.play_error()
			return
		KEY_UP, KEY_W:
			_move(-1)
		KEY_DOWN, KEY_S:
			_move(1)
		KEY_LEFT, KEY_A:
			_adjust(-1)
		KEY_RIGHT, KEY_D:
			_adjust(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_confirm()
		KEY_ESCAPE, KEY_BACKSPACE:
			_go_back()

func _on_meta_hover(meta: Variant) -> void:
	if _tw_active:
		return
	var m := str(meta)
	if m.begins_with("main:") and screen == "main":
		var idx := int(m.substr(5))
		if idx != menu_index:
			menu_index = idx
			_render(true)
	elif screen == "settings":
		var idx := -1
		if m.begins_with("sel:") or m.begins_with("dec:") or m.begins_with("inc:"):
			idx = int(m.substr(4))
		elif m == "set_back":
			idx = SETTINGS_ITEMS.size() - 1
		if idx >= 0 and idx != settings_index:
			settings_index = idx
			_render(true)

func _on_meta_clicked(meta: Variant) -> void:
	if _tw_active:
		_skip_typewriter()
	var m := str(meta)
	if m == "back" or m == "set_back":
		_go_back()
	elif m == "glitch":
		crt.trigger_glitch(0.65, 0.24)
		speaker.play_error()
	elif m == "theme":
		_cycle_theme(1)
	elif m.begins_with("main:"):
		menu_index = int(m.substr(5))
		_confirm()
	elif m.begins_with("sel:"):
		settings_index = int(m.substr(4))
		speaker.play_move()
		_render(true)
	elif m.begins_with("dec:"):
		settings_index = int(m.substr(4))
		_adjust(-1)
	elif m.begins_with("inc:"):
		settings_index = int(m.substr(4))
		_adjust(1)

func _cycle_theme(dir: int) -> void:
	theme_index = wrapi(theme_index + dir, 0, TerminalTheme.count())
	_apply_theme()
	_save_settings()
	speaker.play_move()
	_render(true)

func _move(dir: int) -> void:
	match screen:
		"main":
			menu_index = wrapi(menu_index + dir, 0, MAIN_ITEMS.size())
			speaker.play_move()
			_render(true)
		"settings":
			settings_index = wrapi(settings_index + dir, 0, SETTINGS_ITEMS.size())
			speaker.play_move()
			_render(true)

func _adjust(dir: int) -> void:
	if screen != "settings":
		return
	var item: String = SETTINGS_ITEMS[settings_index]
	if item == "BACK TO MAIN":
		speaker.play_error()
		return
	match item:
		"LANGUAGE":
			lang_index = wrapi(lang_index + dir, 0, TerminalI18N.count())
			_apply_language()
		"THEME":
			theme_index = wrapi(theme_index + dir, 0, TerminalTheme.count())
			_apply_theme()
		"DISPLAY":
			display_mode = wrapi(display_mode + dir, 0, DISPLAY_MODES.size())
			_apply_crt()
		"CRT LEVEL":
			crt_level = wrapi(crt_level + dir, 0, CRT_NAMES.size())
			_apply_crt()
		"GLOW":
			glow_level = wrapi(glow_level + dir, 0, GLOW_NAMES.size())
			_apply_crt()
		"PHOSPHOR":
			phosphor_on = not phosphor_on
			_apply_crt()
		"NOISE":
			noise_level = wrapi(noise_level + dir, 0, NOISE_NAMES.size())
			_apply_crt()
		"TYPEWRITER":
			typewriter_mode = wrapi(typewriter_mode + dir, 0, TYPEWRITER_MODES.size())
		"SFX VOLUME":
			sfx_volume = clampi(sfx_volume + dir * 10, 0, 100)
			_apply_audio()
	_save_settings()
	speaker.play_move()
	_render(true)

func _confirm() -> void:
	match screen:
		"main":
			match menu_index:
				0:
					screen = "shell"
					terminal_panel.clear_input()
					terminal_panel.reset_hint()
					speaker.play_confirm()
				1:
					boot_time = 0.0
					_last_boot_step = -1
					screen = "boot"
					speaker.play_hum()
				2:
					screen = "telemetry"
					speaker.play_confirm()
				3:
					screen = "showcase"
					speaker.play_confirm()
				4:
					settings_index = 0
					screen = "settings"
					speaker.play_confirm()
				5:
					screen = "about"
					speaker.play_confirm()
				6:
					_start_exit()
					return
			_render()
		"settings":
			if SETTINGS_ITEMS[settings_index] == "BACK TO MAIN":
				_go_back()
			else:
				_adjust(1)

func _go_back() -> void:
	match screen:
		"main":
			_start_exit()
		"shell", "telemetry", "showcase", "settings", "about":
			speaker.play_back()
			screen = "main"
			_render()

func _start_exit() -> void:
	if _exit_started:
		return
	_exit_started = true
	speaker.play_back()
	screen = "exit"
	_render(true)
	get_tree().create_timer(0.85).timeout.connect(func() -> void:
		get_tree().quit()
	)
