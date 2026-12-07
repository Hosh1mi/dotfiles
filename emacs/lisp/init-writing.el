;;; init-writing.el --- Markdown (GFM Edit/Reader) & Org-mode -*- lexical-binding: t; -*-

(defun my/markdown-toggle-reader-mode ()
  "Toggle Markdown View/Edit Mode, or preview the current HTML/Dired file in WebKit."
  (interactive)
  (cond
   ((derived-mode-p 'gfm-view-mode 'markdown-view-mode)
    (gfm-mode)
    (message "Markdown Edit Mode"))
   ((derived-mode-p 'markdown-mode)
    (gfm-view-mode)
    (message "Markdown View Mode — press 'e' or Cmd+Shift+R to edit"))
   ((or (derived-mode-p 'html-mode 'mhtml-mode 'html-ts-mode 'dired-mode)
        (and buffer-file-name (string-match-p "\\.html?\\'" buffer-file-name)))
    (my/preview-html-in-browser))
   (t
    (message "Nothing to preview in this buffer"))))

;; Use GitHub Flavored Markdown (`gfm-mode') for all .md files so intra-word
;; underscores (e.g. `kimodo_tech_report.pdf`) are never turned into italics.
(use-package markdown-mode
  :mode (("\\.md\\'" . gfm-mode)
         ("\\.markdown\\'" . gfm-mode))
  :custom
  (markdown-fontify-code-blocks-natively t)
  (markdown-header-scaling nil)
  (markdown-hide-urls t)
  (markdown-hide-markup nil)
  (markdown-enable-math t)
  (markdown-enable-wiki-links t)
  (markdown-asymmetric-header t)
  (markdown-max-image-size '(800 . 600))
  :config
  (my/style-ui-faces)
  ;; Display clean `•` bullets instead of raw `-` or `*` list markers.
  (font-lock-add-keywords
   'gfm-mode
   '(("^\\([ \t]*\\)\\([-*]\\) "
      (0 (progn (compose-region (match-beginning 2) (match-end 2) "•") nil)))))

  ;; Press `e` in view mode to jump straight back to editing.
  (keymap-set gfm-view-mode-map "e" #'my/markdown-toggle-reader-mode)
  (keymap-set markdown-view-mode-map "e" #'my/markdown-toggle-reader-mode)

  ;; View mode: full width, zero line numbers, clean SF Pro Text reading font, scaled headings.
  (defun my/markdown-view-setup ()
    (my/relative-line-numbers-mode -1)
    (my/rln--cleanup)
    (variable-pitch-mode 1)
    (setq-local line-spacing 0.22)
    (face-remap-add-relative 'markdown-header-face-1 :height 1.45)
    (face-remap-add-relative 'markdown-header-face-2 :height 1.28)
    (face-remap-add-relative 'markdown-header-face-3 :height 1.15)
    (face-remap-add-relative 'markdown-header-face-4 :height 1.08)
    (when (display-images-p)
      (markdown-display-inline-images)))

  (add-hook 'gfm-view-mode-hook #'my/markdown-view-setup)
  (add-hook 'markdown-view-mode-hook #'my/markdown-view-setup)

  ;; Edit mode: uniform 1.0x monospace text size, clean line numbers, normal line spacing.
  (add-hook 'markdown-mode-hook
            (lambda ()
              (unless (derived-mode-p 'gfm-view-mode 'markdown-view-mode)
                (when (bound-and-true-p variable-pitch-mode)
                  (variable-pitch-mode -1))
                (setq-local line-spacing 0.14))
              (my/style-ui-faces))))

(use-package org
  :ensure nil
  :custom
  (org-startup-indented t)
  (org-hide-emphasis-markers t)
  (org-pretty-entities t)
  (org-ellipsis " ▾")
  (org-src-fontify-natively t)
  (org-src-tab-acts-natively t)
  (org-edit-src-content-indentation 0))

;; Clean visual styling for Org headings, checkboxes, tags, and tables.
(use-package org-modern
  :hook (org-mode . org-modern-mode))

(provide 'init-writing)
;;; init-writing.el ends here
