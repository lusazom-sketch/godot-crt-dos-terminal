class_name TerminalTheme
extends RefCounted

## Built-in phosphor color palettes for CRT DOS Terminal UI.

const PRESETS: Array[Dictionary] = [
	{
		"id": "green",
		"name": "P31 GREEN",
		"primary": "#00FF41",
		"soft": "#00C832",
		"dim": "#007A1F",
		"muted": "#004614",
		"alert": "#FF5555",
		"bg": "#020703",
		"tint": Color(0.0, 1.0, 0.25, 1.0),
	},
	{
		"id": "amber",
		"name": "P3 AMBER",
		"primary": "#FFB642",
		"soft": "#E09224",
		"dim": "#8A5610",
		"muted": "#4B2E08",
		"alert": "#FF4F38",
		"bg": "#090501",
		"tint": Color(1.0, 0.62, 0.12, 1.0),
	},
	{
		"id": "white",
		"name": "P4 MONO",
		"primary": "#E2EEFF",
		"soft": "#B3C7E0",
		"dim": "#5E728A",
		"muted": "#2F3B4A",
		"alert": "#FF6666",
		"bg": "#05070A",
		"tint": Color(0.75, 0.86, 1.0, 1.0),
	},
	{
		"id": "cyan",
		"name": "ICE CYAN",
		"primary": "#38F2FF",
		"soft": "#19B7C7",
		"dim": "#0B6975",
		"muted": "#06363D",
		"alert": "#FF6B5E",
		"bg": "#010709",
		"tint": Color(0.12, 0.9, 1.0, 1.0),
	},
	{
		"id": "red",
		"name": "ALERT RED",
		"primary": "#FF4D42",
		"soft": "#D9322B",
		"dim": "#821A16",
		"muted": "#420B09",
		"alert": "#FFD166",
		"bg": "#090202",
		"tint": Color(1.0, 0.22, 0.16, 1.0),
	},
]

static func count() -> int:
	return PRESETS.size()

static func get_preset(index: int) -> Dictionary:
	return PRESETS[wrapi(index, 0, PRESETS.size())]
