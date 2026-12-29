class_name DOSShell
extends RefCounted

## Reusable virtual DOS command shell for Godot 4 games (puzzles, lore terminals, hacking).
## Supports virtual directories, locked/encrypted files, history, tab completion, and custom commands.

signal theme_requested(theme_name: String)
signal glitch_requested()
signal beep_requested()
signal exit_requested()
signal puzzle_solved()

var cwd: String = "C:\\"
var prompt_prefix: String = "C:\\>"
var history: Array[String] = []
var history_index: int = -1
var output_lines: Array[String] = []
var max_lines: int = 160
var commands_run: int = 0
var last_cmd_valid: bool = true
var seen_dirs: Dictionary = {}
var read_files: Dictionary = {}
var unlocked_files: Dictionary = {}
var solved: bool = false

var _fs: Dictionary = {}
var _custom_commands: Dictionary = {}

const BUILTIN_COMMANDS := [
	"HELP", "DIR", "LS", "CD", "TYPE", "CAT", "UNLOCK", "CLS", "CLEAR",
	"VER", "ECHO", "HINT", "STATUS", "THEME", "GLITCH", "BEEP", "EXIT", "MENU",
]

func setup_filesystem(fs: Dictionary, start_dir: String = "C:\\") -> void:
	_fs = fs.duplicate(true)
	cwd = start_dir
	prompt_prefix = cwd + ">"
	unlocked_files.clear()
	seen_dirs.clear()
	read_files.clear()
	output_lines.clear()
	commands_run = 0
	last_cmd_valid = true
	solved = false

func update_filesystem(fs: Dictionary) -> void:
	_fs = fs.duplicate(true)

func register_command(cmd_name: String, handler: Callable) -> void:
	_custom_commands[cmd_name.to_upper()] = handler

func get_prompt() -> String:
	return cwd + ">"

func clear_screen() -> void:
	output_lines.clear()

func add_line(text: String) -> void:
	output_lines.append(text)
	if output_lines.size() > max_lines:
		output_lines.remove_at(0)

func add_lines(lines: Array) -> void:
	for line in lines:
		add_line(str(line))

func execute(raw_input: String) -> void:
	var trimmed := raw_input.strip_edges()
	add_line(get_prompt() + " " + raw_input)
	if trimmed.is_empty():
		return

	history.append(trimmed)
	history_index = history.size()
	commands_run += 1

	var parts := trimmed.split(" ", false)
	var cmd := parts[0].to_upper()
	var args: Array[String] = []
	for i in range(1, parts.size()):
		args.append(parts[i])

	if _custom_commands.has(cmd):
		last_cmd_valid = true
		var handler: Callable = _custom_commands[cmd]
		handler.call(args)
		return

	last_cmd_valid = true
	match cmd:
		"HELP", "?":
			_cmd_help()
		"DIR", "LS":
			_cmd_dir()
		"CD":
			_cmd_cd(args)
		"TYPE", "CAT":
			_cmd_type(args)
		"UNLOCK":
			_cmd_unlock(args)
		"CLS", "CLEAR":
			clear_screen()
		"VER":
			add_line("RETRO-DOS KERNEL v1.0 [GDScript Virtual Shell]")
		"ECHO":
			add_line(" ".join(args))
		"THEME":
			var target := args[0].to_lower() if args.size() > 0 else "next"
			theme_requested.emit(target)
		"GLITCH":
			glitch_requested.emit()
			add_line("[WARN] Signal interference injected.")
		"BEEP":
			beep_requested.emit()
			add_line("PC Speaker: 880 Hz pulse.")
		"EXIT", "MENU":
			exit_requested.emit()
		_:
			last_cmd_valid = false
			add_line("Bad command or file name: " + parts[0])
			add_line("Type HELP for available commands.")

func history_prev(current_text: String) -> String:
	if history.is_empty():
		return current_text
	history_index = maxi(0, history_index - 1)
	return history[history_index]

func history_next() -> String:
	if history.is_empty():
		return ""
	history_index = mini(history.size(), history_index + 1)
	if history_index >= history.size():
		return ""
	return history[history_index]

func autocomplete(raw_input: String) -> String:
	var stripped := raw_input.lstrip(" ")
	if stripped.is_empty():
		return raw_input
	var space_idx := stripped.find(" ")
	if space_idx == -1:
		var prefix := stripped.to_upper()
		var candidates: Array[String] = []
		for c in BUILTIN_COMMANDS:
			if c.begins_with(prefix):
				candidates.append(c)
		for k in _custom_commands.keys():
			if str(k).begins_with(prefix) and not candidates.has(str(k)):
				candidates.append(str(k))
		if candidates.size() == 1:
			return candidates[0] + " "
		if candidates.size() > 1:
			add_line("  " + "  ".join(candidates))
		return raw_input

	# Complete filename or directory in current folder
	var cmd_part := stripped.substr(0, space_idx + 1)
	var arg_prefix := stripped.substr(space_idx + 1).strip_edges().to_upper()
	var dir_data: Dictionary = _fs.get(cwd, {})
	var matches: Array[String] = []
	for dir_name in dir_data.get("dirs", []):
		if str(dir_name).to_upper().begins_with(arg_prefix):
			matches.append(str(dir_name))
	var files: Dictionary = dir_data.get("files", {})
	for fname in files.keys():
		if str(fname).to_upper().begins_with(arg_prefix):
			matches.append(str(fname))
	if matches.size() == 1:
		return cmd_part + matches[0]
	if matches.size() > 1:
		add_line("  " + "  ".join(matches))
	return raw_input

func get_file_key(dir_path: String, fname: String) -> String:
	return dir_path + fname.to_upper()

func is_file_unlocked(dir_path: String, fname: String) -> bool:
	return bool(unlocked_files.get(get_file_key(dir_path, fname), false))

func get_locked_total() -> int:
	var count := 0
	for dir_path in _fs.keys():
		var files: Dictionary = _fs[dir_path].get("files", {})
		for fname in files.keys():
			if bool(files[fname].get("locked", false)):
				count += 1
	return count

func _cmd_help() -> void:
	add_lines([
		"AVAILABLE COMMANDS:",
		"  DIR / LS              List files & folders",
		"  CD <folder|..|\\>      Change directory",
		"  TYPE <file>           Read a text file",
		"  UNLOCK <file> <key>   Unlock encrypted file",
		"  HINT / STATUS         Show puzzle hint & progress",
		"  DISARM <code>         Submit override code",
		"  THEME [color]         green|amber|white|cyan|red",
		"  GLITCH / BEEP / CLS   Effects & clear screen",
		"  EXIT                  Return to main menu",
	])

func _cmd_dir() -> void:
	seen_dirs[cwd] = true
	var dir_data: Dictionary = _fs.get(cwd, {})
	add_line("Directory of " + cwd)
	add_line("")
	if cwd != "C:\\":
		add_line("  ..              <DIR>")
	for d in dir_data.get("dirs", []):
		add_line("  %-15s <DIR>" % str(d))
	var files: Dictionary = dir_data.get("files", {})
	for fname in files.keys():
		var entry: Dictionary = files[fname]
		var locked := bool(entry.get("locked", false)) and not is_file_unlocked(cwd, fname)
		var tag := "[LOCKED]" if locked else "%5d B" % str(entry.get("content", "")).length()
		add_line("  %-15s %s" % [str(fname), tag])
	add_line("")

func _cmd_cd(args: Array[String]) -> void:
	if args.is_empty():
		add_line(cwd)
		return
	var target := args[0].to_upper().replace("/", "\\")
	if target == "\\" or target == "C:\\":
		cwd = "C:\\"
		prompt_prefix = get_prompt()
		return
	if target == "..":
		if cwd == "C:\\":
			return
		var trimmed := cwd.trim_suffix("\\")
		var last := trimmed.rfind("\\")
		cwd = trimmed.substr(0, last + 1) if last >= 0 else "C:\\"
		prompt_prefix = get_prompt()
		return
	var next_path := cwd + target + "\\"
	if _fs.has(next_path):
		cwd = next_path
		prompt_prefix = get_prompt()
		return
	if _fs.has("C:\\" + target + "\\"):
		cwd = "C:\\" + target + "\\"
		prompt_prefix = get_prompt()
		return
	add_line("Path not found: " + args[0])
	last_cmd_valid = false

func _cmd_type(args: Array[String]) -> void:
	if args.is_empty():
		add_line("Usage: TYPE <filename>")
		return
	var fname := args[0].to_upper()
	var dir_data: Dictionary = _fs.get(cwd, {})
	var files: Dictionary = dir_data.get("files", {})
	var matched_key := ""
	for k in files.keys():
		if str(k).to_upper() == fname:
			matched_key = str(k)
			break
	if matched_key == "":
		add_line("File not found: " + args[0])
		last_cmd_valid = false
		return
	var entry: Dictionary = files[matched_key]
	if bool(entry.get("locked", false)) and not is_file_unlocked(cwd, matched_key):
		add_line("[ACCESS DENIED] " + matched_key + " is encrypted.")
		var hint_msg := str(entry.get("locked_hint", ""))
		if not hint_msg.is_empty():
			add_line("Hint: " + hint_msg)
		add_line("Use: UNLOCK " + matched_key + " <password>")
		glitch_requested.emit()
		return
	read_files[get_file_key(cwd, matched_key)] = true
	var content := str(entry.get("content", ""))
	for line in content.split("\n"):
		add_line(line)

func _cmd_unlock(args: Array[String]) -> void:
	if args.size() < 2:
		add_line("Usage: UNLOCK <filename> <password>")
		return
	var fname := args[0].to_upper()
	var attempt := args[1].to_upper()
	var dir_data: Dictionary = _fs.get(cwd, {})
	var files: Dictionary = dir_data.get("files", {})
	var matched_key := ""
	for k in files.keys():
		if str(k).to_upper() == fname:
			matched_key = str(k)
			break
	if matched_key == "":
		add_line("File not found: " + args[0])
		last_cmd_valid = false
		return
	var entry: Dictionary = files[matched_key]
	if not bool(entry.get("locked", false)):
		add_line(matched_key + " is not encrypted.")
		return
	if is_file_unlocked(cwd, matched_key):
		add_line(matched_key + " is already unlocked.")
		return
	var pw := str(entry.get("password", "")).to_upper()
	if attempt == pw:
		unlocked_files[get_file_key(cwd, matched_key)] = true
		add_line("[OK] " + matched_key + " unlocked! Run: TYPE " + matched_key)
		beep_requested.emit()
	else:
		last_cmd_valid = false
		add_line("[ERROR] Invalid password for " + matched_key + ".")
		glitch_requested.emit()
