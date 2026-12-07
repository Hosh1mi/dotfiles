;;; init-dired.el --- Supercharged Dired file manager -*- lexical-binding: t; -*-

(use-package dired
  :ensure nil
  :custom
  ;; Use Homebrew GNU ls (`gls`) so folders always group cleanly at the top.
  (insert-directory-program (or (executable-find "gls") "ls"))
  (dired-listing-switches
   (if (executable-find "gls")
       "-alh --group-directories-first"
     "-alh"))
  ;; Reuse a single buffer as you navigate directories.
  (dired-kill-when-opening-new-dired-buffer t)
  ;; When two Dired panes are open side-by-side, copy/move defaults to the other pane.
  (dired-dwim-target t)
  (dired-auto-revert-buffer t)
  (dired-recursive-copies 'always)
  (dired-recursive-deletes 'top)
  :hook ((dired-mode . dired-hide-details-mode)
         (dired-mode . my/dired-restore-zoom))
  :bind (:map dired-mode-map
              ("DEL"       . dired-up-directory)
              ("-"         . dired-up-directory)
              ("W"         . my/preview-html-in-browser)
              ("<mouse-2>" . dired-mouse-find-file)))

;; Remember Dired zoom level as you navigate into subfolders or up to parent folders.
(defvar my/dired-zoom-level 0
  "Persisted `text-scale-mode-amount' shared across Dired navigation.")

(defun my/dired-restore-zoom ()
  "Re-apply `my/dired-zoom-level' when entering a new Dired directory buffer."
  (when (and (numberp my/dired-zoom-level) (/= my/dired-zoom-level 0))
    (text-scale-set my/dired-zoom-level)))

(defun my/dired-record-zoom (&rest _args)
  "Save the current zoom level whenever zooming inside a Dired buffer."
  (when (derived-mode-p 'dired-mode)
    (setq my/dired-zoom-level
          (if (bound-and-true-p text-scale-mode) text-scale-mode-amount 0))))

(advice-add #'text-scale-increase :after #'my/dired-record-zoom)
(advice-add #'text-scale-decrease :after #'my/dired-record-zoom)
(advice-add #'text-scale-set      :after #'my/dired-record-zoom)

;; Colorize files, folders, sizes, and dates cleanly inside Dired.
(use-package diredfl
  :hook (dired-mode . diredfl-mode))

;; File and folder icons inside Dired.
;; Use `tab-width 3` (instead of nerd-icons-dired's default 1) so proportional
;; icons of slightly different widths (like `src`'s `<>` vs folder icons) all
;; snap to the exact same vertical column.
(use-package nerd-icons-dired
  :after nerd-icons
  :hook ((dired-mode . nerd-icons-dired-mode)
         (nerd-icons-dired-mode . (lambda () (setq-local tab-width 3)))))

(provide 'init-dired)
;;; init-dired.el ends here
