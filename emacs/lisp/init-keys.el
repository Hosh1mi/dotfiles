;;; init-keys.el --- Ergonomic macOS keybindings & Option+Space leader menu -*- lexical-binding: t; -*-

;; Modifier layout on macOS GUI:
;; - Left Command  -> Super (`s-`)  : Familiar macOS shortcuts (Cmd+S/C/V/Z/F/P/B/E/I...)
;; - Right Command -> Control (`C-`): Use your RIGHT THUMB for any Emacs Ctrl shortcut!
;; - Option        -> Meta (`M-`)   : Classic Meta (Option+X, Option+Space leader menu)
(when (eq system-type 'darwin)
  (setq ns-command-modifier 'super
        ns-right-command-modifier 'control
        ns-option-modifier 'meta
        ns-right-option-modifier 'meta))

;; Helper commands for smooth everyday workflows.
(defun my/open-init-file ()
  "Open ~/.emacs.d/init.el for quick editing."
  (interactive)
  (find-file user-init-file))

(defun my/smart-open-file ()
  "Open a file in the current project if in one, otherwise prompt with find-file."
  (interactive)
  (if (project-current)
      (project-find-file)
    (call-interactively #'find-file)))

(defun my/reset-text-scale ()
  "Reset buffer text zoom to default size."
  (interactive)
  (text-scale-set 0))

;; Thumb-friendly macOS Command (`s-`) bindings.
(keymap-global-set "s-s" #'save-buffer)
(keymap-global-set "s-c" #'kill-ring-save)
(keymap-global-set "s-x" #'kill-region)
(keymap-global-set "s-v" #'yank)
(keymap-global-set "s-z" #'undo-only)
(keymap-global-set "s-Z" #'undo-redo)
(keymap-global-set "s-a" #'mark-whole-buffer)
(keymap-global-set "s-w" #'my/close-tab-or-pane)
(keymap-global-set "s-R" #'my/markdown-toggle-reader-mode)
(keymap-global-set "s-q" #'save-buffers-kill-terminal)
(keymap-global-set "s-." #'keyboard-quit)
(keymap-global-set "s-," #'my/open-init-file)
(keymap-global-set "s-/" #'comment-line)

;; Navigation, search, file explorer, and AI on Command (`s-`).
(keymap-global-set "s-p" #'my/smart-open-file)
(keymap-global-set "s-o" #'find-file)
(keymap-global-set "s-P" #'execute-extended-command)
(keymap-global-set "s-b" #'consult-buffer)
(keymap-global-set "s-B" #'consult-buffer-other-tab)
(keymap-global-set "s-f" #'consult-line)
(keymap-global-set "s-F" #'consult-ripgrep)
(keymap-global-set "s-e" #'dired-jump)
(keymap-global-set "s-i" #'gptel)
(keymap-global-set "s-I" #'gptel-menu)
(keymap-global-set "C-c a" #'ai-code-menu)

;; Windows, tabs & text zoom.
(keymap-global-set "s-t"  #'tab-bar-new-tab)
(keymap-global-set "s-W"  #'tab-bar-close-tab)
(keymap-global-set "s-d"  #'my/split-right-and-follow)
(keymap-global-set "s-D"  #'my/split-below-and-follow)
(keymap-global-set "s-\\" #'my/split-right-and-follow)
(keymap-global-set "s-|"  #'my/split-below-and-follow)
(keymap-global-set "s-["  #'tab-bar-switch-to-prev-tab)
(keymap-global-set "s-]"  #'tab-bar-switch-to-next-tab)
(keymap-global-set "s-{"  #'tab-bar-switch-to-prev-tab)
(keymap-global-set "s-}"  #'tab-bar-switch-to-next-tab)
(dotimes (i 9)
  (let ((n (1+ i)))
    (keymap-global-set (format "s-%d" n)
                       (lambda () (interactive) (my/tab-bar-select-nth n)))))
(keymap-global-set "s-="  #'text-scale-increase)
(keymap-global-set "s-+"  #'text-scale-increase)
(keymap-global-set "s--"  #'text-scale-decrease)
(keymap-global-set "s-0"  #'my/reset-text-scale)

;; Allow Escape to close minibuffer prompts cleanly in GUI mode.
(when (display-graphic-p)
  (keymap-set minibuffer-local-map "<escape>" #'abort-recursive-edit))

;;; ----------------------------------------------------------------------------
;;; Discoverable Leader Menu on Option+Space (`M-SPC`)
;;; ----------------------------------------------------------------------------
;; Press Option+Space and wait 0.3s to see every category in which-key!

(defvar-keymap my/leader-files-map
  :doc "File commands"
  "f" #'find-file
  "p" #'my/smart-open-file
  "r" #'consult-recent-file
  "d" #'consult-fd
  "e" #'dired-jump
  "s" #'save-buffer
  "c" #'my/open-init-file)

(defvar-keymap my/leader-buffers-map
  :doc "Buffer commands"
  "b" #'consult-buffer
  "t" #'consult-buffer-other-tab
  "k" #'kill-current-buffer
  "i" #'ibuffer
  "r" #'revert-buffer-quick)

(defvar-keymap my/leader-search-map
  :doc "Search commands"
  "s" #'consult-line
  "g" #'consult-ripgrep
  "f" #'consult-fd
  "o" #'consult-imenu)

(defvar-keymap my/leader-windows-map
  :doc "Window & tab layout commands"
  "v" #'my/split-right-and-follow
  "s" #'my/split-below-and-follow
  "o" #'other-window
  "d" #'delete-window
  "1" #'delete-other-windows
  "=" #'balance-windows
  "t" #'tab-bar-new-tab
  "c" #'tab-bar-close-tab
  "r" #'tab-bar-rename-tab
  "n" #'tab-bar-switch-to-next-tab
  "p" #'tab-bar-switch-to-prev-tab)

(defvar-keymap my/leader-ai-map
  :doc "AI (Antigravity / ai-code & gptel) commands"
  "c" #'ai-code-menu
  "g" #'my/open-antigravity
  "z" #'ai-code-antigravity-cli-switch-to-buffer
  "a" #'gptel
  "m" #'gptel-menu
  "s" #'gptel-send
  "r" #'gptel-rewrite)

(defvar-keymap my/leader-code-map
  :doc "IDE / Code commands (Eglot & Flymake)"
  "d" #'xref-find-definitions
  "r" #'xref-find-references
  "n" #'eglot-rename
  "a" #'eglot-code-actions
  "f" #'eglot-format
  "h" #'eldoc-box-help-at-point
  "e" #'consult-flymake
  "c" #'compile)

(defvar-keymap my/leader-open-map
  :doc "Open tools & terminals"
  "t" #'my/open-vterm
  "a" #'my/open-antigravity
  "c" #'my/open-claude
  "b" #'my/open-browser
  "p" #'my/preview-html-in-browser
  "e" #'eshell
  "m" #'vterm-copy-mode)

(defvar-keymap my/leader-music-map
  :doc "Apple Music player & controls"
  "m"   #'my/music-open-player
  "t"   #'pitch-checker
  "T"   #'pitch-checker-mode-line-mode
  "SPC" #'my/music-play-pause
  "p"   #'my/music-play-pause
  "n"   #'my/music-next
  "b"   #'my/music-prev
  "z"   #'my/music-toggle-shuffle
  "r"   #'my/music-cycle-repeat
  "+"   #'my/music-vol-up
  "="   #'my/music-vol-up
  "-"   #'my/music-vol-down
  "l"   #'my/music-play-playlist
  "s"   #'my/music-search-and-play)

(defvar-keymap my/leader-git-map
  :doc "Git commands"
  "g" #'magit-status
  "d" #'magit-dispatch
  "n" #'diff-hl-next-hunk
  "p" #'diff-hl-previous-hunk
  "r" #'diff-hl-revert-hunk)

(defvar-keymap my/leader-toggles-map
  :doc "UI & editor toggles"
  "t" #'my/switch-catppuccin-flavor
  "f" #'my/switch-font
  "r" #'my/markdown-toggle-reader-mode
  "l" #'my/relative-line-numbers-mode
  "w" #'visual-line-mode
  "u" #'vundo)

(defvar-keymap my/leader-help-map
  :doc "Help & learning"
  "k" #'describe-key
  "f" #'describe-function
  "v" #'describe-variable
  "t" #'help-with-tutorial)

(defvar-keymap my/leader-map
  :doc "Main leader menu (Option+Space)"
  "SPC" #'execute-extended-command
  "f"   (cons "files"   my/leader-files-map)
  "b"   (cons "buffers" my/leader-buffers-map)
  "c"   (cons "code"    my/leader-code-map)
  "o"   (cons "open"    my/leader-open-map)
  "m"   (cons "music"   my/leader-music-map)
  "s"   (cons "search"  my/leader-search-map)
  "w"   (cons "windows" my/leader-windows-map)
  "a"   (cons "ai"      my/leader-ai-map)
  "g"   (cons "git"     my/leader-git-map)
  "t"   (cons "toggles" my/leader-toggles-map)
  "h"   (cons "help"    my/leader-help-map))

(keymap-global-set "M-SPC" my/leader-map)

(provide 'init-keys)
;;; init-keys.el ends here
