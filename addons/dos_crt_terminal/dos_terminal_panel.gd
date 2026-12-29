class_name DOSTerminalPanel
extends Control

## Drop-in interactive DOS terminal widget for Godot 4.
## Owns a DOSShell, RichTextLabel rendering, blinking cursor, history, TAB autocomplete,
## BBCode escaping, and optional adaptive idle hint timer.

signal command_executed(raw_input: String, is_valid: bool)
signal theme_requested(theme_name: String)
signal glitch_requested()
signal beep_requested()
signal exit_requested()
signal idle_hint_triggered()
signal key_tick()

@export var visible_lines: int = 14
@export var font_size: int = 24
@export var idle_hint_seconds: float = 10.0
@export var bad_commands_for_hint: int = 2
@export var max_input_length: int = 42
@export var theme_index: int = 0
@export var show_cursor: bool = true
@export var active: bool = true:
	set(value):
		active = value
		visible = value
		if active:
			_cursor_on = true
			_cursor_timer = 0.0
			refresh()

var shell: DOSShell = DOSShell.new()
var header_lines: PackedStringArray = PackedStringArray()
var input_text: String = ""
var hint_visible: bool = false

var _output: RichTextLabel
var _cursor_timer: float = 0.0
var _cursor_on: bool = true
var _idle_timer: float = 0.0
var _bad_cmds: int = 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_output = get_node_or_null("Output") as RichTextLabel
	if _output == null:
		_output = RichTextLabel.new()
		_output.name = "Output"
		_output.set_anchors_preset(Control.PRESET_FULL_RECT)
		_output.bbcode_enabled = true
		_output.scroll_active = false
		_output.scroll_following = false
		_output.shortcut_keys_enabled = false
		_output.deselect_on_focus_loss_enabled = false
		_output.focus_mode = Control.FOCUS_NONE
		_output.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_output)

	shell.theme_requested.connect(func(n: String) -> void: theme_requested.emit(n))
	shell.glitch_requested.connect(func() -> void: glitch_requested.emit())
	shell.beep_requested.connect(func() -> void: beep_requested.emit())
	shell.exit_requested.connect(func() -> void: exit_requested.emit())

	set_terminal_font_size(font_size)
	apply_theme_index(theme_index)
	visible = active
	refresh()

func set_terminal_font(font: Font) -> void:
	if _output == null or font == null:
		return
	for key in ["normal_font", "bold_font", "mono_font"]:
		_output.add_theme_font_override(key, font)

func set_terminal_font_size(size_px: int) -> void:
	font_size = size_px
	if _output == null:
		return
	for key in ["normal_font_size", "bold_font_size", "mono_font_size"]:
		_output.add_theme_font_size_override(key, size_px)

func apply_theme_index(index: int) -> void:
	theme_index = wrapi(index, 0, TerminalTheme.count())
	if _output != null:
		var t := TerminalTheme.get_preset(theme_index)
		_output.add_theme_color_override("default_color", Color.html(t["soft"]))
	refresh()

func reset_hint() -> void:
	_idle_timer = 0.0
	_bad_cmds = 0
	hint_visible = false

func clear_input() -> void:
	input_text = ""
	_cursor_on = true
	_cursor_timer = 0.0
	refresh()

func _process(delta: float) -> void:
	if not active:
		return
	var dirty := false
	if show_cursor:
		_cursor_timer += delta
		if _cursor_timer >= 0.48:
			_cursor_timer = 0.0
			_cursor_on = not _cursor_on
			dirty = true
	if idle_hint_seconds > 0.0 and not hint_visible:
		_idle_timer += delta
		if _idle_timer >= idle_hint_seconds:
			hint_visible = true
			idle_hint_triggered.emit()
			dirty = true
	if dirty:
		refresh()

func _input(event: InputEvent) -> void:
	if not active:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	handle_key(event)
	get_viewport().set_input_as_handled()

func handle_key(event: InputEventKey) -> void:
	_cursor_on = true
	_cursor_timer = 0.0
	match event.keycode:
		KEY_ESCAPE:
			exit_requested.emit()
		KEY_ENTER, KEY_KP_ENTER:
			var cmd := input_text
			input_text = ""
			shell.execute(cmd)
			var non_empty := not cmd.strip_edges().is_empty()
			if shell.last_cmd_valid and non_empty:
				reset_hint()
			elif non_empty:
				_bad_cmds += 1
				if bad_commands_for_hint > 0 and _bad_cmds >= bad_commands_for_hint and not hint_visible:
					hint_visible = true
					idle_hint_triggered.emit()
			command_executed.emit(cmd, shell.last_cmd_valid)
			refresh()
		KEY_BACKSPACE:
			if not input_text.is_empty():
				input_text = input_text.substr(0, input_text.length() - 1)
				key_tick.emit()
				refresh()
		KEY_TAB:
			input_text = shell.autocomplete(input_text)
			key_tick.emit()
			refresh()
		KEY_UP:
			input_text = shell.history_prev(input_text)
			key_tick.emit()
			refresh()
		KEY_DOWN:
			input_text = shell.history_next()
			key_tick.emit()
			refresh()
		_:
			if event.unicode >= 32 and event.unicode < 127 and input_text.length() < max_input_length:
				input_text += char(event.unicode)
				key_tick.emit()
				refresh()

func refresh() -> void:
	if _output == null:
		return
	var t := TerminalTheme.get_preset(theme_index)
	var lines := PackedStringArray()
	for h in header_lines:
		lines.append(h)
	var start := maxi(0, shell.output_lines.size() - visible_lines)
	for i in range(start, shell.output_lines.size()):
		var raw := shell.output_lines[i]
		var safe := _escape_bbcode(raw)
		if raw.begins_with("***") or raw.begins_with("[OK]"):
			lines.append("[color=%s]%s[/color]" % [t["primary"], safe])
		elif raw.begins_with("[ACCESS") or raw.begins_with("[ERROR") or raw.begins_with("[DENIED") or raw.begins_with("[WARN"):
			lines.append("[color=%s]%s[/color]" % [t["alert"], safe])
		elif raw.begins_with("C:\\"):
			lines.append("[color=%s]%s[/color]" % [t["soft"], safe])
		else:
			lines.append(safe)
	var cursor := ("█" if _cursor_on else " ") if show_cursor else ""
	lines.append("[color=%s]%s %s%s[/color]" % [
		t["primary"], _escape_bbcode(shell.get_prompt()), _escape_bbcode(input_text), cursor
	])
	_output.text = "\n".join(lines)

func _escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")
