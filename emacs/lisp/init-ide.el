;;; init-ide.el --- Eglot LSP, Flymake, eldoc-box, diff-hl & Magit -*- lexical-binding: t; -*-

;; Built-in LSP client (Eglot) wired to Homebrew LLVM `clangd` for C/C++.
;; Lazy-started on a short idle timer so opening .cpp files is completely instant.
(defun my/eglot-lazy-start ()
  "Start Eglot lazily after the buffer is displayed and idle for 0.6s."
  (let ((buf (current-buffer)))
    (run-with-idle-timer
     0.6 nil
     (lambda ()
       (when (and (buffer-live-p buf)
                  (eq buf (current-buffer)))
         (with-current-buffer buf
           (unless (and (fboundp 'eglot-managed-p) (eglot-managed-p))
             (eglot-ensure))))))))

(use-package eglot
  :ensure nil
  :defer t
  :hook ((c-mode c++-mode) . my/eglot-lazy-start)
  :custom
  (eglot-autoshutdown t)
  (eglot-sync-connect nil)
  (eglot-extend-to-xref t)
  (eglot-events-buffer-config '(:size 0 :format full))
  :config
  (add-to-list 'eglot-server-programs
               '((c-mode c++-mode)
                 . ("clangd"
                    "--background-index"
                    "--clang-tidy"
                    "--completion-style=detailed"
                    "--header-insertion=iwyu"))))

;; Built-in Flymake inline error/warning messages right at the end of the line.
(use-package flymake
  :ensure nil
  :custom
  (flymake-show-diagnostics-at-end-of-line 'short)
  (flymake-fringe-indicator-position 'right-fringe))

;; Sleek floating documentation tooltip for LSP hover info (positioned cleanly
;; below the tab bar; press Option+Space c h to pop it right at cursor).
(use-package eldoc-box
  :after eglot
  :hook (eglot-managed-mode . eldoc-box-hover-mode)
  :custom
  (eldoc-idle-delay 0.5)
  (eldoc-box-max-pixel-width 520)
  (eldoc-box-max-pixel-height 300)
  (eldoc-box-cleanup-interval 0.5)
  (eldoc-box-clear-with-C-g t)
  :config
  ;; Give the tooltip comfortable inner padding and gentle line spacing.
  (setf (alist-get 'left-fringe eldoc-box-frame-parameters) 14
        (alist-get 'right-fringe eldoc-box-frame-parameters) 14
        (alist-get 'internal-border-width eldoc-box-frame-parameters) 1
        (alist-get 'line-spacing eldoc-box-frame-parameters) 0.18)

  (defun my/eldoc-box-polish-buffer ()
    "Add subtle top/bottom padding, clean word wrapping, and trim stray `-` lines."
    (let ((inhibit-read-only t))
      (setq-local word-wrap t
                  truncate-lines nil)
      (save-excursion
        ;; Remove lone `-` lines emitted by clangd markdown formatting.
        (goto-char (point-min))
        (while (re-search-forward "^[ \t]*-[ \t]*\n" nil t)
          (replace-match ""))
        ;; Add subtle half-line padding at top and bottom so text never hugs the border.
        (goto-char (point-min))
        (insert (propertize "\n" 'face '(:height 0.45)))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (insert (propertize " " 'face '(:height 0.45))))))
  (add-hook 'eldoc-box-buffer-hook #'my/eldoc-box-polish-buffer)

  (defun my/eldoc-box-position (width height)
    "Position eldoc-box in the upper corner below any active tab bar."
    (let* ((pos (eldoc-box--default-upper-corner-position-function width height))
           (tab-h (or (and (fboundp 'tab-bar-height) (tab-bar-height nil t)) 0))
           (border (or (frame-parameter nil 'internal-border-width) 0))
           (top-y (+ border tab-h 12)))
      (cons (car pos) (max (cdr pos) top-y))))
  (setq eldoc-box-position-function #'my/eldoc-box-position)
  (my/style-ui-faces))

;; Live Git diff bars (green/yellow/red) in the left fringe between line numbers and code.
(use-package diff-hl
  :demand t
  :hook ((magit-pre-refresh . diff-hl-magit-pre-refresh)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :config
  (global-diff-hl-mode 1)
  (diff-hl-flydiff-mode 1)
  (my/style-ui-faces))

;; Git porcelain (Magit).
(use-package magit
  :commands (magit-status magit-dispatch))

(provide 'init-ide)
;;; init-ide.el ends here
