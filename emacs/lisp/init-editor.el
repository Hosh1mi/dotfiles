;;; init-editor.el --- Sane defaults, indentation, relative line numbers & discoverability -*- lexical-binding: t; -*-

;; UTF-8 everywhere.
(set-default-coding-systems 'utf-8)
(prefer-coding-system 'utf-8)

;; Quality-of-life basics.
(setq use-short-answers t                  ; Type y/n instead of yes/no
      ring-bell-function 'ignore           ; No audible beep
      confirm-kill-emacs 'y-or-n-p         ; Avoid accidental quit
      delete-by-moving-to-trash t          ; Move deleted files to macOS Trash
      require-final-newline t
      scroll-conservatively 101            ; Scroll line-by-line instead of jumping
      scroll-margin 0                      ; Zero scroll margin prevents trackpad twitching
      fast-but-imprecise-scrolling t
      mouse-wheel-scroll-amount '(2 ((shift) . 1)) ; Smooth, predictable trackpad scroll
      mouse-wheel-progressive-speed nil    ; No sudden trackpad acceleration jumps
      mouse-wheel-follow-mouse t
      mouse-wheel-tilt-scroll t
      mouse-wheel-flip-direction t
      tab-always-indent 'complete
      sentence-end-double-space nil)

;; 4 spaces per tab across Emacs and common programming modes (including C/C++).
(setq-default indent-tabs-mode nil         ; Insert spaces instead of hard tabs
              tab-width 4
              standard-indent 4
              cursor-type '(bar . 2)       ; Sleek 2px vertical bar cursor (like modern macOS editors)
              cursor-in-non-selected-windows nil) ; Hide distracting hollow cursor in inactive panes

(setq c-default-style '((java-mode . "java")
                        (awk-mode  . "awk")
                        (other     . "k&r"))
      c-basic-offset 4
      c-ts-mode-indent-offset 4
      js-indent-level 4
      css-indent-offset 4
      sh-basic-offset 4
      python-indent-offset 4)

;; Show clean "C++" / "C" in the status bar instead of cryptic "C++//l".
(with-eval-after-load 'cc-mode
  (advice-add 'c-update-modeline :override #'ignore))

;; Clean, colorized compilation output that auto-scrolls to the end.
(setq compilation-scroll-output t)
(add-hook 'compilation-filter-hook #'ansi-color-compilation-filter)

;; Modern editor behaviors (all built into Emacs 31).
(delete-selection-mode 1)                  ; Typing replaces selected text
(global-auto-revert-mode 1)                ; Auto-reload files changed outside Emacs
(setq global-auto-revert-non-file-buffers t)
(recentf-mode 1)                           ; Track recently opened files
(setq recentf-max-saved-items 100)
(savehist-mode 1)                          ; Remember minibuffer/search history
(save-place-mode 1)                        ; Reopen files at previous cursor line
(electric-pair-mode 1)                     ; Auto-close quotes and brackets
(show-paren-mode 1)                        ; Highlight matching brackets
(column-number-mode 1)                     ; Show line:column in the status bar

;; Subtle highlight on the active line (disabled in terminals/shells where
;; asynchronous output and prompt lines without trailing newlines cause clipped
;; partial-line highlight artifacts).
(setq global-hl-line-buffers
      '(not (or (lambda (b) (buffer-local-value 'cursor-face-highlight-mode b))
                (lambda (b) (string-match-p "\\` " (buffer-name b)))
                minibufferp
                (derived-mode . term-mode)
                (derived-mode . vterm-mode)
                (derived-mode . eshell-mode)
                (derived-mode . shell-mode)
                (derived-mode . comint-mode)
                (derived-mode . eat-mode)
                (derived-mode . xwidget-webkit-mode)
                (derived-mode . my/apple-music-mode))))
(when (fboundp 'global-hl-line-unhighlight-all)
  (global-hl-line-unhighlight-all))
(global-hl-line-mode 1)

(defun my/disable-hl-line ()
  "Disable line highlighting in the current buffer."
  (setq-local global-hl-line-mode nil)
  (when (fboundp 'global-hl-line-unhighlight)
    (global-hl-line-unhighlight))
  (hl-line-mode -1))

(dolist (hook '(term-mode-hook eshell-mode-hook shell-mode-hook comint-mode-hook))
  (add-hook hook #'my/disable-hl-line))

;; Keep built-in `term' / `ansi-term' buffers clean (matching `vterm-mode-hook').
(add-hook 'term-mode-hook
          (lambda ()
            (setq-local line-spacing 0
                        corfu-auto nil)
            (when (bound-and-true-p corfu-mode)
              (corfu-mode -1))
            (when (bound-and-true-p my/relative-line-numbers-mode)
              (my/relative-line-numbers-mode -1))))
(repeat-mode 1)                            ; Repeat multi-key commands ergonomically

;; Prevent accidental two-finger trackpad pinch/Ctrl-scroll zooming (use Cmd+= / Cmd+- instead).
(keymap-global-set "<pinch>" #'ignore)
(keymap-global-set "C-<wheel-up>" #'ignore)
(keymap-global-set "C-<wheel-down>" #'ignore)
(keymap-global-set "C-<mouse-4>" #'ignore)
(keymap-global-set "C-<mouse-5>" #'ignore)

;; Vim/Neovim-style hybrid relative line numbers:
;; - Current line number is LEFT-aligned (sticks out to the left), bold & bright.
;; - Relative numbers above/below are RIGHT-aligned in a separate column.
;; - Only renders visible lines in each window, cached for zero typing lag.
(defvar-local my/rln--overlays nil)
(defvar-local my/rln--state nil)

(defun my/rln--clear-window (win)
  "Remove line-number overlays belonging to WIN."
  (let ((kept nil))
    (dolist (ov my/rln--overlays)
      (if (or (not (overlay-buffer ov)) (eq (overlay-get ov 'window) win))
          (delete-overlay ov)
        (push ov kept)))
    (setq my/rln--overlays kept)))

(defun my/rln--render-window (win)
  "Render left-aligned current / right-aligned relative line numbers in WIN."
  (when (and (window-live-p win)
             (eq (window-buffer win) (current-buffer)))
    (let* ((wstart (window-start win))
           (wend (window-end win t))
           (wpt (window-point win))
           (tick (buffer-chars-modified-tick))
           (cur-line (line-number-at-pos wpt t))
           (scale (if (bound-and-true-p text-scale-mode)
                      (expt text-scale-mode-step text-scale-mode-amount)
                    1.0))
           (state (list win wstart wend cur-line tick scale)))
      (unless (equal (alist-get win my/rln--state) state)
        (setf (alist-get win my/rln--state) state)
        (let* ((max-line (line-number-at-pos (point-max) t))
               (width (max 4 (+ 1 (length (number-to-string max-line)))))
               (margin-cols (max 2 (ceiling (* (+ width 0.25) scale))))
               (cur-fmt (format "%%-%dd" width))
               (rel-fmt (format "%%%dd " (1- width))))
          ;; Scale left margin width with text zoom so numbers never clip or crowd code.
          (unless (eql (car (window-margins win)) margin-cols)
            (set-window-margins win margin-cols (cdr (window-margins win))))
          (my/rln--clear-window win)
          (save-excursion
            (goto-char wstart)
            (beginning-of-line)
            (let ((ln (line-number-at-pos (point) t))
                  (done nil))
              (while (and (not done) (<= (point) wend))
                (let* ((is-cur (= ln cur-line))
                       (str (if is-cur
                                (propertize (format cur-fmt cur-line)
                                            'face 'line-number-current-line)
                              (propertize (format rel-fmt (abs (- ln cur-line)))
                                          'face 'line-number)))
                       (ov (make-overlay (point) (point))))
                  (overlay-put ov 'window win)
                  (overlay-put ov 'my-rln t)
                  (overlay-put ov 'before-string
                               (propertize " " 'display `((margin left-margin) ,str)))
                  (push ov my/rln--overlays))
                (setq ln (1+ ln))
                (when (or (/= (forward-line 1) 0) (not (bolp)))
                  (setq done t))))))))))

(defun my/rln--update (&optional win _start)
  "Update relative line numbers for WIN or all windows showing current buffer."
  (when (bound-and-true-p my/relative-line-numbers-mode)
    (if (window-live-p win)
        (my/rln--render-window win)
      (dolist (w (get-buffer-window-list (current-buffer) nil t))
        (my/rln--render-window w)))))

(defun my/rln--cleanup ()
  "Remove all relative line-number overlays and reset left margin in current buffer."
  (remove-overlays (point-min) (point-max) 'my-rln t)
  (setq my/rln--overlays nil
        my/rln--state nil)
  (setq-local left-margin-width 0)
  (dolist (w (get-buffer-window-list (current-buffer) nil t))
    (set-window-margins w 0 (cdr (window-margins w)))))

(define-minor-mode my/relative-line-numbers-mode
  "Display Neovim-style relative line numbers with left-aligned current line."
  :lighter nil
  (if my/relative-line-numbers-mode
      (progn
        (when (bound-and-true-p display-line-numbers-mode)
          (display-line-numbers-mode -1))
        (setq-local left-margin-width 4)
        (add-hook 'post-command-hook #'my/rln--update nil t)
        (add-hook 'window-scroll-functions #'my/rln--update nil t)
        (add-hook 'window-configuration-change-hook #'my/rln--update nil t)
        (add-hook 'text-scale-mode-hook #'my/rln--update nil t)
        (add-hook 'change-major-mode-hook #'my/rln--cleanup nil t)
        (my/rln--update))
    (remove-hook 'post-command-hook #'my/rln--update t)
    (remove-hook 'window-scroll-functions #'my/rln--update t)
    (remove-hook 'window-configuration-change-hook #'my/rln--update t)
    (remove-hook 'text-scale-mode-hook #'my/rln--update t)
    (remove-hook 'change-major-mode-hook #'my/rln--cleanup t)
    (my/rln--cleanup)))

(add-hook 'prog-mode-hook #'my/relative-line-numbers-mode)
(add-hook 'text-mode-hook #'my/relative-line-numbers-mode)

;; Soft word wrap in text, markdown, and org buffers.
(add-hook 'text-mode-hook #'visual-line-mode)

;; Built-in which-key: shows a live cheat sheet whenever you pause mid-shortcut.
(use-package which-key
  :ensure nil
  :custom
  (which-key-idle-delay 0.3)
  (which-key-sort-order 'which-key-key-order-alpha)
  (which-key-add-column-padding 2)
  :config
  (which-key-mode 1))

;; Visual undo tree (press M-SPC t u to visually browse edit history).
(use-package vundo
  :commands vundo
  :custom
  (vundo-glyph-alist vundo-unicode-symbols))

(provide 'init-editor)
;;; init-editor.el ends here
