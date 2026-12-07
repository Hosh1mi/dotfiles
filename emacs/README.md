# macOS Emacs Config

A fast, modern, Catppuccin-themed GNU Emacs 31 configuration tailored for macOS GUI workflows.

## Highlights

- **Appearance & UI**: Catppuccin Mocha theme (`Option+Space t t` to switch flavors), live coding font switcher (`Option+Space t f`, default `Iosevka`), `doom-modeline`, `nerd-icons`, auto-hiding equal-width frame-level `tab-bar` (split panes live inside each tab), `rainbow-delimiters`, and async `fastfetch` `*scratch*` buffer.
- **Navigation & Completion**: `vertico`, `orderless`, `marginalia`, `consult`, `corfu`, `which-key`, `vundo`, and Neovim-style hybrid relative line numbers.
- **IDE & Git**: Built-in `eglot` (preconfigured for `clangd` C/C++), `flymake` inline diagnostics, `eldoc-box` hover tooltips, `diff-hl` fringe bars, and `magit`.
- **Terminals & Tools**: `vterm` (`Option+Space o t`), Antigravity CLI via `ai-code` (`C-c a` / `Option+Space o a`), dedicated Claude Code split pane (`Option+Space o c`), built-in WebKit browser (`xwidget-webkit` with Catppuccin URL bar and HTML live-reload), `gptel` AI chat (auto-detects `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `OPENAI_API_KEY`), and a custom Apple Music player + LRCLIB synced lyrics module (`lisp/apple-music.el`).
- **Writing**: GitHub Flavored Markdown (`gfm-mode`) with Edit/Reader view toggle (`Cmd+Shift+R`) and `org-mode` with `org-modern`.

## Layout

```text
.emacs.d/
├── early-init.el            # Startup GC tuning & pre-frame macOS UI defaults
├── init.el                  # Entry point loading modular lisp/init-*.el components
└── lisp/
    ├── init-core.el         # GC restore, PATH/Homebrew, custom/backups & packages
    ├── init-ui.el           # Catppuccin theme, fonts, icons, doom-modeline & *scratch*
    ├── init-tabs.el         # Frame-level equal-width tab-bar & independent split panes
    ├── init-editor.el       # Defaults, 4-space indent, relative line numbers, which-key, vundo
    ├── init-completion.el   # Vertico, Orderless, Marginalia, Consult, Corfu & Eshell
    ├── init-dired.el        # Dired, persisted zoom, diredfl & icons
    ├── init-writing.el      # Markdown (GFM Edit/Reader view), Org-mode & org-modern
    ├── init-ide.el          # Eglot (clangd), Flymake, eldoc-box, diff-hl & Magit
    ├── init-tools.el        # gptel AI, vterm, Claude Code, WebKit browser, Apple Music & tuner
    ├── init-keys.el         # macOS modifiers, Cmd shortcuts & Option+Space leader menu
    └── apple-music.el       # Apple Music controller, playlists & synced lyrics
```

## Requirements

- **GNU Emacs 31+** (GUI build with `xwidget` support if using the built-in WebKit browser)
- **macOS** (for Apple Music integration, `ns-*` modifier mapping, and Retina smoothing)
- **Optional CLI tools** (via Homebrew): `ripgrep` (`rg`), `fd`, `coreutils` (`gls`), `llvm` (`clangd`), `cmake` & `libtool` (for `vterm`), `fastfetch`
- **Recommended fonts**: `Iosevka` (or `Maple Mono NF CN`, `JetBrains Mono`, `SF Mono`), `MesloLGS Nerd Font Propo`, `Noto Sans CJK SC`

## Installation

```sh
git clone <your-repo-url> ~/.emacs.d
```

Launch Emacs—packages from GNU ELPA, NonGNU ELPA, and MELPA install automatically on first startup.

## Keybindings

### macOS Modifiers
- **Left Command** -> Super (`s-`) for standard macOS shortcuts (`Cmd+S`, `Cmd+C/V/X`, `Cmd+Z/Shift+Z`, `Cmd+P`, `Cmd+B/Shift+B`, `Cmd+F`, `Cmd+T`, `Cmd+D/Shift+D` or `Cmd+\/|` to split, `Cmd+W/Shift+W`, `Cmd+=/-`, `Cmd+1..9`)
- **Right Command** -> Control (`C-`)
- **Option** -> Meta (`M-`)

### Leader Menu (`Option+Space`)
Pause briefly after `Option+Space` to view all commands in `which-key`:

| Prefix | Category |
| --- | --- |
| `M-SPC f` | Files (`find-file`, project file, recent, `fd`, Dired, `init.el`) |
| `M-SPC b` | Buffers (`consult-buffer`, kill, `ibuffer`, revert) |
| `M-SPC s` | Search (`consult-line`, `ripgrep`, `fd`, `imenu`) |
| `M-SPC w` | Windows (split, switch, delete, balance) |
| `M-SPC c` | Code / LSP (definitions, references, rename, actions, format, Flymake, compile) |
| `M-SPC o` | Open (`vterm`, Antigravity CLI, Claude Code, WebKit browser, HTML preview, `eshell`) |
| `M-SPC g` | Git (`magit-status`, `magit-dispatch`, `diff-hl` hunks) |
| `M-SPC a` | AI (`ai-code-menu`, Antigravity CLI, `gptel`) |
| `M-SPC m` | Apple Music & pitch checker |
| `M-SPC t` | Toggles (theme flavor, font, Markdown reader, line numbers, wrap, `vundo`) |
| `M-SPC h` | Help |
