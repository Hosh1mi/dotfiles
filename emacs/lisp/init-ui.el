;;; init-ui.el --- Catppuccin theme, fonts, icons, modeline & *scratch* -*- lexical-binding: t; -*-

(defun my/style-ui-faces ()
  "Apply Catppuccin polish to line numbers, mode-line, tab-bar, and window dividers."
  (when (fboundp 'catppuccin-color)
    ;; Make the current line number stand out cleanly (no mismatched background box).
    (set-face-attribute 'line-number nil
                        :foreground (catppuccin-color 'overlay0)
                        :background (catppuccin-color 'base)
                        :height 1.0
                        :weight 'normal)
    (set-face-attribute 'line-number-current-line nil
                        :foreground (catppuccin-color 'peach)
                        :background (catppuccin-color 'base)
                        :height 1.0
                        :weight 'bold)
    ;; Sleek, flat status bar with a subtle top hairline (no chunky box borders).
    (set-face-attribute 'mode-line nil
                        :background (catppuccin-color 'mantle)
                        :foreground (catppuccin-color 'text)
                        :overline (catppuccin-color 'surface0)
                        :box nil)
    (set-face-attribute 'mode-line-inactive nil
                        :background (catppuccin-color 'crust)
                        :foreground (catppuccin-color 'overlay0)
                        :overline (catppuccin-color 'surface0)
                        :box nil)
    (when (facep 'doom-modeline-bar)
      (set-face-attribute 'doom-modeline-bar nil :background (catppuccin-color 'mantle))
      (set-face-attribute 'doom-modeline-bar-inactive nil :background (catppuccin-color 'crust)))
    ;; Clean Catppuccin styling for header-line (used as browser address bar in WebKit).
    (set-face-attribute 'header-line nil
                        :background (catppuccin-color 'mantle)
                        :foreground (catppuccin-color 'text)
                        :underline (catppuccin-color 'surface0)
                        :box `(:line-width (-1 . 6) :color ,(catppuccin-color 'mantle)))
    ;; Subtle 1px hairline between split windows so panes look crisp and connected.
    (dolist (face '(window-divider window-divider-first-pixel window-divider-last-pixel))
      (set-face-attribute face nil
                          :foreground (catppuccin-color 'surface0)))
    ;; Rich Catppuccin Blue for folder icons in Find File / completion menus.
    (when (facep 'nerd-icons-completion-dir-face)
      (set-face-attribute 'nerd-icons-completion-dir-face nil
                          :foreground (catppuccin-color 'blue)))
    ;; Seamless Catppuccin styling for auto-hiding, full-width equal tabs (built-in tab-bar).
    (when (facep 'tab-bar-tab)
      (let ((mantle (catppuccin-color 'mantle))
            (base (catppuccin-color 'base))
            (text (catppuccin-color 'text))
            (overlay (catppuccin-color 'overlay1))
            (blue (catppuccin-color 'blue))
            (peach (catppuccin-color 'peach))
            (surface0 (catppuccin-color 'surface0))
            (surface1 (catppuccin-color 'surface1)))
        (set-face-attribute 'tab-bar nil
                            :background mantle :foreground overlay
                            :height 0.95 :box nil :underline nil)
        (set-face-attribute 'tab-bar-tab nil
                            :background base :foreground text :weight 'bold
                            :box `(:line-width (-1 . 6) :color ,base)
                            :underline `(:color ,blue :position t))
        (set-face-attribute 'tab-bar-tab-inactive nil
                            :background mantle :foreground overlay :weight 'normal
                            :box `(:line-width (-1 . 6) :color ,mantle)
                            :underline nil)
        (set-face-attribute 'tab-bar-tab-highlight nil
                            :background surface1 :foreground text
                            :box `(:line-width (-1 . 6) :color ,surface1))
        (when (facep 'my/tab-bar-modified-face)
          (set-face-attribute 'my/tab-bar-modified-face nil
                              :foreground peach :weight 'bold))
        (when (facep 'my/tab-bar-close-highlight)
          (set-face-attribute 'my/tab-bar-close-highlight nil
                              :foreground peach))
        (when (facep 'my/tab-bar-sep-face)
          (set-face-attribute 'my/tab-bar-sep-face nil
                              :background surface0 :foreground surface0
                              :box `(:line-width (-1 . 6) :color ,surface0)))))
    ;; Catppuccin Markdown styling: uniform 1.0x size in Edit mode (View mode scales headings locally).
    (when (facep 'markdown-header-face-1)
      (let ((mantle (catppuccin-color 'mantle))
            (surface0 (catppuccin-color 'surface0))
            (subtext1 (catppuccin-color 'subtext1)))
        (set-face-attribute 'markdown-header-face-1 nil :foreground (catppuccin-color 'red)      :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-header-face-2 nil :foreground (catppuccin-color 'peach)    :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-header-face-3 nil :foreground (catppuccin-color 'yellow)   :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-header-face-4 nil :foreground (catppuccin-color 'green)    :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-header-face-5 nil :foreground (catppuccin-color 'sapphire) :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-header-face-6 nil :foreground (catppuccin-color 'lavender) :weight 'bold :height 1.0)
        (set-face-attribute 'markdown-code-face nil :inherit 'fixed-pitch :background mantle :extend t)
        (set-face-attribute 'markdown-inline-code-face nil :inherit 'fixed-pitch :background surface0 :foreground (catppuccin-color 'peach))
        (set-face-attribute 'markdown-blockquote-face nil :foreground subtext1 :slant 'italic)
        (set-face-attribute 'markdown-bold-face nil :foreground (catppuccin-color 'text) :weight 'bold)
        (set-face-attribute 'markdown-italic-face nil :foreground (catppuccin-color 'flamingo) :slant 'italic)
        (set-face-attribute 'markdown-link-face nil :foreground (catppuccin-color 'blue) :underline nil)))
    ;; Catppuccin styling for eldoc-box hover popups and diff-hl Git margin bars.
    (when (facep 'eldoc-box-body)
      (set-face-attribute 'eldoc-box-body nil
                          :background (catppuccin-color 'mantle)
                          :foreground (catppuccin-color 'subtext1)
                          :height 0.88))
    (when (facep 'eldoc-box-border)
      (set-face-attribute 'eldoc-box-border nil
                          :background (catppuccin-color 'surface0)))
    (when (facep 'diff-hl-insert)
      (set-face-attribute 'diff-hl-insert nil
                          :foreground (catppuccin-color 'green)
                          :background (catppuccin-color 'green))
      (set-face-attribute 'diff-hl-change nil
                          :foreground (catppuccin-color 'yellow)
                          :background (catppuccin-color 'yellow))
      (set-face-attribute 'diff-hl-delete nil
                          :foreground (catppuccin-color 'red)
                          :background (catppuccin-color 'red)))))

(use-package catppuccin-theme
  :init
  ;; Available flavors: 'mocha (darkest), 'macchiato, 'frappe, 'latte (light)
  (setq catppuccin-flavor 'mocha)
  :config
  (load-theme 'catppuccin :no-confirm)
  (my/style-ui-faces))

(defun my/switch-catppuccin-flavor ()
  "Interactively switch between Catppuccin flavors."
  (interactive)
  (let* ((flavors '("mocha" "macchiato" "frappe" "latte"))
         (choice (intern (completing-read "Catppuccin flavor: " flavors nil t))))
    (setq catppuccin-flavor choice)
    (catppuccin-reload)
    (my/style-ui-faces)
    (when (eq system-type 'darwin)
      (set-frame-parameter nil 'ns-appearance
                           (if (eq choice 'latte) 'light 'dark)))
    (message "Switched Catppuccin flavor to %s" choice)))

;; Clean 1px vertical hairline dividing split windows.
(setq window-divider-default-places 'right-only
      window-divider-default-right-width 1)
(window-divider-mode 1)

;; Typography: Iosevka by default, SF Pro Text for reading (Markdown View / Lyrics),
;; plus live font switcher (`Option+Space t f`).
(when (eq system-type 'darwin)
  (setq ns-use-thin-smoothing t))

(defvar my/font-presets
  '(("Maple Mono NF CN" :height 145 :cjk "Noto Sans CJK SC")
    ("JetBrains Mono"   :height 145 :cjk "Noto Sans CJK SC")
    ("Iosevka"          :height 155 :cjk "Noto Sans CJK SC")
    ("SF Mono"          :height 140 :cjk "Noto Sans CJK SC"))
  "Curated coding font presets with tuned sizes and tight, natural CJK font.")

(defvar my/current-font "Iosevka"
  "Currently active coding font preset name.")

(defun my/apply-font (name)
  "Apply coding font preset NAME along with matching CJK and reading fonts."
  (when (display-graphic-p)
    (let* ((spec (cdr (assoc name my/font-presets)))
           (height (or (plist-get spec :height) 145))
           (cjk-pref (plist-get spec :cjk))
           (mono (or (and (find-font (font-spec :name name)) name)
                     (seq-find (lambda (f) (find-font (font-spec :name f)))
                               '("Maple Mono NF CN" "JetBrains Mono" "SF Mono" "Menlo"))))
           (sans (seq-find (lambda (f) (find-font (font-spec :name f)))
                           '("SF Pro Text" "SF Compact Text" "Helvetica Neue")))
           (cjk  (seq-find (lambda (f) (and f (find-font (font-spec :name f))))
                           (list cjk-pref "Noto Sans CJK SC" "PingFang SC" "STHeiti"))))
      (when mono
        (setq my/current-font mono)
        (set-face-attribute 'default nil :family mono :height height)
        ;; Use relative float height (1.0) so `fixed-pitch' (e.g. Markdown inline code
        ;; and code blocks) scales properly with `text-scale-mode' (Cmd+= / Cmd+-).
        (set-face-attribute 'fixed-pitch nil :family mono :height 1.0))
      (when sans
        (set-face-attribute 'variable-pitch nil :family sans :height 1.0))
      (when cjk
        (dolist (charset '(han kana cjk-misc bopomofo))
          (set-fontset-font t charset (font-spec :family cjk)))))
    (setq-default line-spacing 0.14)
    (when (fboundp 'fringe-mode)
      (fringe-mode '(6 . 4)))))

(defun my/setup-font ()
  "Apply the currently selected coding font preset."
  (my/apply-font my/current-font))

(defun my/switch-font ()
  "Interactively switch between installed coding fonts in real time."
  (interactive)
  (let ((choice (completing-read
                 (format "Coding font (current: %s): " my/current-font)
                 (mapcar #'car my/font-presets) nil t)))
    (my/apply-font choice)
    (message "Switched coding font to %s" choice)))

(my/setup-font)
(add-hook 'after-make-frame-functions (lambda (_) (my/setup-font)))

;; Use the Proportional ("Propo") Nerd Font variant for icons so every icon
;; reports its true width and never clips or overlaps adjacent text.
(use-package nerd-icons
  :custom
  (nerd-icons-font-family "MesloLGS Nerd Font Propo")
  (nerd-icons-scale-factor 1.1)
  :config
  ;; Replace the blocky default folder icon with a sleeker Material Design folder.
  (when-let* ((entry (assoc ".?" nerd-icons-dir-icon-alist)))
    (setcdr entry '(nerd-icons-mdicon "nf-md-folder" :face nerd-icons-blue))))

;; Clean, minimal status bar (edge-to-edge, no vertical legend strip or noisy clutter).
(use-package doom-modeline
  :after nerd-icons
  :custom
  (doom-modeline-height 32)
  (doom-modeline-bar-width 1)
  (doom-modeline-icon t)
  (doom-modeline-major-mode-icon t)
  (doom-modeline-buffer-file-name-style 'file-name-with-project)
  (doom-modeline-buffer-encoding nil)
  (doom-modeline-minor-modes nil)
  (doom-modeline-percent-position nil)
  :config
  (doom-modeline-def-segment my/apple-music
    (when (and (doom-modeline--active)
               (not (derived-mode-p 'my/apple-music-mode))
               (boundp 'my/music--status)
               my/music--status
               (not (string-empty-p my/music--status)))
      (concat my/music--status "  ")))
  (doom-modeline-def-segment my/pitch-checker
    (when (and (doom-modeline--active)
               (bound-and-true-p pitch-checker-mode-line-mode)
               (boundp 'pitch-checker--mode-line-string)
               (stringp pitch-checker--mode-line-string)
               (not (string-empty-p pitch-checker--mode-line-string)))
      (concat (string-trim pitch-checker--mode-line-string) "  ")))
  (doom-modeline-def-modeline 'main
    '(bar buffer-info buffer-position selection-info)
    '(my/pitch-checker my/apple-music vcs check lsp major-mode))
  (doom-modeline-def-modeline 'special
    '(bar buffer-info buffer-position)
    '(my/pitch-checker my/apple-music major-mode))
  (doom-modeline-mode 1)
  ;; Make the height-strut bar invisible (matches mode-line background cleanly).
  (set-face-attribute 'doom-modeline-bar nil :background (catppuccin-color 'mantle))
  (set-face-attribute 'doom-modeline-bar-inactive nil :background (catppuccin-color 'crust))
  (my/style-ui-faces))

;; Colorize nested parentheses/brackets/braces in code using Catppuccin hues.
(use-package rainbow-delimiters
  :hook (prog-mode . rainbow-delimiters-mode))

;; Populate *scratch* asynchronously with colorized `fastfetch` output.
(defun my/populate-scratch-fastfetch ()
  "Fill *scratch* with ANSI-colorized `fastfetch' output (non-blocking)."
  (interactive)
  (when-let* ((bin (executable-find "fastfetch")))
    (let ((chunks nil))
      (make-process
       :name "scratch-fastfetch"
       :command (list bin "--pipe" "false")
       :connection-type 'pipe
       :stderr (get-buffer-create " *fastfetch-stderr*")
       :noquery t
       :filter (lambda (_proc str) (push str chunks))
       :sentinel
       (lambda (proc _event)
         (when (eq (process-status proc) 'exit)
           (let ((output (string-replace "\r" "" (apply #'concat (nreverse chunks))))
                 (buf (get-buffer-create "*scratch*")))
             (unless (string-empty-p output)
               (require 'ansi-color)
               (with-current-buffer buf
                 (let ((inhibit-read-only t)
                       (ansi-color-apply-face-function
                        (lambda (beg end face)
                          (put-text-property beg end 'face face))))
                   (erase-buffer)
                   (insert "\n" output "\n")
                   (ansi-color-apply-on-region (point-min) (point-max))
                   (goto-char (point-min))
                   (set-buffer-modified-p nil)))))))))))

(add-hook 'emacs-startup-hook #'my/populate-scratch-fastfetch)

(provide 'init-ui)
;;; init-ui.el ends here
