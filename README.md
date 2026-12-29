# Godot CRT DOS Terminal

A lightweight, **true drop-in Godot 4 plugin**: **CRT shader overlay + pure-code PC Speaker synth + interactive DOS Terminal widget + 5 phosphor themes + 3-language i18n (`EN / 中文 / РУ`)**.

Ships with a playable 5-minute **terminal mystery puzzle (`RELAY-09`)** demonstrating the full plugin — zero copyrighted audio, zero bloat textures, OFL-1.1 pixel font.

![Godot CRT DOS Terminal Demo](docs/demo.gif)

---

## Drop Into Your Project (2 Steps)

1. Copy `addons/dos_crt_terminal/` into your Godot 4 project and enable **"Godot CRT DOS Terminal"** in **Project Settings → Plugins**.
2. Drag either ready-made prefab scene into your scene tree:
   - **`res://addons/dos_crt_terminal/crt_overlay.tscn`** — full-rect CRT post-process overlay (barrel curvature, scanlines, phosphor smear, 12-tap bloom, optional noise, `trigger_glitch()`).
   - **`res://addons/dos_crt_terminal/dos_terminal_panel.tscn`** — self-contained interactive DOS terminal (blinking cursor, `↑/↓` history, `TAB` autocomplete, BBCode escaping, adaptive idle hints, Inspector `@export` settings).

### Quick Code Example

```gdscript
# 1. Put crt_overlay.tscn at the top of your UI scene:
$CRTOverlay.set_phosphor_tint(TerminalTheme.get_preset(1)["tint"]) # P3 AMBER
$CRTOverlay.trigger_glitch(0.6, 0.2)

# 2. Put dos_terminal_panel.tscn anywhere in your UI scene:
$TerminalPanel.shell.setup_filesystem({
    "C:\\": {
        "dirs": [],
        "files": {
            "SECRET.TXT": {
                "locked": true,
                "password": "0451",
                "content": "Access granted.",
            },
        },
    },
})
$TerminalPanel.refresh()

# 3. Optional: add a Node with pc_speaker.gd for pure-code retro beeps:
$PCSpeaker.play_confirm()
```

---

## Included Addon Files

| File | Purpose |
| --- | --- |
| `plugin.cfg` / `plugin.gd` | Godot 4 plugin descriptor |
| `crt_overlay.tscn` / `.gd` / `crt_terminal.gdshader` | Reusable full-rect CRT shader overlay |
| `dos_terminal_panel.tscn` / `.gd` | Ready-to-use interactive DOS terminal UI widget |
| `dos_shell.gd` | Virtual filesystem, commands, history, TAB complete |
| `pc_speaker.gd` | In-memory square-wave PC Speaker synthesizer |
| `terminal_theme.gd` | 5 built-in phosphor palettes (`GREEN/AMBER/WHITE/CYAN/RED`) |
| `terminal_i18n.gd` | Live `EN / 中文 / РУ` UI & puzzle text pack |

---

## Controls (Demo Scene)

- **Menus & Settings**: `↑↓/WS` select · `←→/AD` adjust · `Enter` confirm · Mouse click supported (`[-]/[+]` and `[<]/[>]` in Settings) · `T` cycle theme · `G` glitch
- **Command Prompt (`C:\>`)**: `Enter` run · `Tab` autocomplete · `↑↓` history · `Esc` back to menu
  - Try: `DIR`, `TYPE README.TXT`, `CD MAIL`, `HINT`, `LANG zh`, `THEME amber`, `GLITCH`, `BEEP`

---

## 中文简介

真正的 **Godot 4 开箱即用复古 CRT 终端插件**：

1. 复制 `addons/dos_crt_terminal/` 进工程 → 项目设置启用插件。
2. 直接拖两个预制场景进树里就能用：
   - `crt_overlay.tscn`：满屏 CRT 显像管滤镜（曲率/扫描线/拖影/辉光/故障撕裂）
   - `dos_terminal_panel.tscn`：自带光标闪烁、历史键、`TAB` 补全、延迟提示的完整 DOS 终端控件
3. 零外部版权素材：代码 **MIT**，自带 `Fusion Pixel 12px` 像素字体（**OFL-1.1**，原生支持中/英/俄），音效全内存实时合成。

---

## License & Credits

- **Directed & designed by**: **Matta** (`lusazom-sketch` / `MatteaLusazo`)
- **AI collaboration**:
  - Original CRT shader & DOS prototype co-built with **DeepSeek V4.1 Flash** (via Hermes)
  - Plugin packaging, `DOSShell` puzzle, 3-language i18n & demo GIF built with **Gemini (Antigravity)**
- **Code & Shaders**: [MIT License](LICENSE)
- **Bundled Font**: `Fusion Pixel 12px Monospaced (zh_hans)` — **SIL Open Font License 1.1** (`assets/fonts/OFL-FusionPixel.txt`).
