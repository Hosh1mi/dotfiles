;;; init.el --- Beginner-friendly, ergonomic macOS Emacs config -*- lexical-binding: t; -*-

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

(require 'init-core)        ; Startup GC, PATH/Homebrew, custom/backup paths & packages
(require 'init-ui)          ; Catppuccin theme, fonts, icons, doom-modeline & *scratch*
(require 'init-tabs)        ; Frame-level equal-width tab-bar & independent split panes
(require 'init-editor)      ; Defaults, indentation, hybrid relative line numbers, which-key, vundo
(require 'init-completion)  ; Vertico, Orderless, Marginalia, Consult, Corfu & Eshell
(require 'init-dired)       ; Supercharged Dired, persisted zoom, diredfl & icons
(require 'init-writing)     ; Markdown (GFM Edit/Reader view), Org-mode & org-modern
(require 'init-ide)         ; Eglot (clangd), Flymake, eldoc-box, diff-hl & Magit
(require 'init-tools)       ; gptel AI, vterm, Claude Code, WebKit browser, Apple Music & tuner
(require 'init-keys)        ; macOS modifiers, Cmd (`s-') bindings & Option+Space leader menu

;;; init.el ends here
