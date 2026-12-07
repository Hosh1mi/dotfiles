;;; init-completion.el --- Vertico, Orderless, Marginalia, Consult, Corfu & Eshell -*- lexical-binding: t; -*-

;; Vertical completion list in the minibuffer.
(use-package vertico
  :custom
  (vertico-count 14)
  (vertico-cycle t)
  :init
  (vertico-mode 1))

;; Match words in any order (e.g. "init em" matches "~/.emacs.d/init.el").
;; Avoid `partial-completion` on files so Tab never puts the cursor in the middle
;; of a filename like `test|.cpp`.
(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides
   '((file (styles basic orderless))
     (eglot (styles orderless basic))
     (eglot-capf (styles orderless basic)))))

;; Helpful descriptions next to commands, files, and buffers.
(defun my/human-file-size (bytes)
  "Format BYTES into a clear human-readable size with units (e.g. 6.0 KB, 97 B)."
  (cond
   ((< bytes 1024) (format "%d B" bytes))
   ((< bytes (* 1024 1024)) (format "%.1f KB" (/ bytes 1024.0)))
   ((< bytes (* 1024 1024 1024)) (format "%.1f MB" (/ bytes (* 1024.0 1024.0))))
   (t (format "%.1f GB" (/ bytes (* 1024.0 1024.0 1024.0))))))

(defun my/marginalia-annotate-local-file (cand)
  "Clean, human-readable file annotations (no cryptic permissions or folder byte counts)."
  (marginalia--in-minibuffer
    (when-let* ((attrs (ignore-errors
                         (file-attributes (substitute-in-file-name
                                           (marginalia--full-candidate cand))
                                          'integer))))
      (let* ((is-dir (eq t (file-attribute-type attrs)))
             (size-str (if is-dir
                           "Folder"
                         (my/human-file-size (file-attribute-size attrs))))
             (size-face (if is-dir 'marginalia-file-priv-dir 'marginalia-size)))
        (marginalia--fields
         (size-str :face size-face :width -9)
         ((marginalia--time (file-attribute-modification-time attrs))
          :face 'marginalia-date :width -12))))))

(use-package marginalia
  :init
  (marginalia-mode 1)
  :config
  (advice-add #'marginalia--annotate-local-file :override #'my/marginalia-annotate-local-file))

;; Crisp Nerd Font icons in the minibuffer (files, buffers, commands).
(use-package nerd-icons-completion
  :after (marginalia nerd-icons)
  :custom
  (nerd-icons-completion-icon-size 1.05)
  :config
  (nerd-icons-completion-mode 1)
  (nerd-icons-completion-marginalia-setup)
  (my/style-ui-faces))

;; Live-preview search, buffer switching, ripgrep, and fast file finding.
(use-package consult
  :custom
  (consult-preview-key 'any)
  :config
  ;; Use Vertico/Consult when pressing Tab in Shell/Compile prompts & Eshell
  ;; so selecting `test.cpp` completes cleanly with the cursor at the end.
  (setq completion-in-region-function #'consult-completion-in-region)
  ;; Narrow previews slightly for ripgrep/fd to keep things snappy.
  (consult-customize
   consult-ripgrep consult-fd consult-recent-file
   :preview-key "M-.")

  ;; Include open frame tabs inside `Cmd+B' (`consult-buffer') when 2+ tabs exist
  ;; (type `t SPC' to narrow to tabs, or select any tab to jump directly to it).
  (defvar my/consult-source-tab-bar
    `(:name     "Tabs"
      :narrow   ?t
      :category tab
      :items    ,(lambda ()
                   (when (and (bound-and-true-p tab-bar-mode)
                              (> (length (funcall tab-bar-tabs-function)) 1))
                     (let ((idx 0))
                       (mapcar (lambda (tab)
                                 (setq idx (1+ idx))
                                 (propertize (format "%d: %s" idx (alist-get 'name tab))
                                             'my-tab-index idx))
                               (funcall tab-bar-tabs-function)))))
      :action   ,(lambda (cand)
                   (when-let* ((idx (get-text-property 0 'my-tab-index cand)))
                     (tab-bar-select-tab idx))))
    "Consult buffer source for switching directly to open `tab-bar' tabs.")

  (add-to-list 'consult-buffer-sources 'my/consult-source-tab-bar))

;; Lightweight in-buffer popup autocompletion as you type.
;; - Disabled in minibuffer and shells (eshell/shell/comint) so it never gets in
;;   the way of pressing Enter to execute commands.
;; - Unbind RET in corfu-map so Enter ALWAYS executes/inserts a newline on the
;;   first press; use Tab to accept a completion.
(use-package corfu
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.2)
  (corfu-auto-prefix 2)
  (corfu-cycle t)
  (corfu-preselect 'prompt)
  (corfu-quit-no-match 'separator)
  (global-corfu-minibuffer nil)
  :bind (:map corfu-map
              ("RET" . nil)
              ("<return>" . nil))
  :init
  (global-corfu-mode 1)
  :config
  (dolist (hook '(eshell-mode-hook shell-mode-hook comint-mode-hook term-mode-hook))
    (add-hook hook (lambda ()
                     (corfu-mode -1)
                     (setq-local corfu-auto nil)))))

;; Eshell ergonomics: make `clear` erase scrollback and place the prompt cleanly
;; at the top of the window (just like iTerm2).
(use-package eshell
  :ensure nil
  :custom
  (eshell-scroll-show-maximum-output nil)
  :config
  (with-eval-after-load 'esh-mode
    (defun my/eshell-clear-to-top (orig-fn &optional _clear-scrollback)
      "Always clear Eshell scrollback so the prompt sits cleanly at the top."
      (funcall orig-fn t))
    (advice-add #'eshell/clear :around #'my/eshell-clear-to-top)))

;; Icons next to inline autocomplete suggestions.
(use-package nerd-icons-corfu
  :after (corfu nerd-icons)
  :config
  (add-to-list 'corfu-margin-formatters #'nerd-icons-corfu-formatter))

(provide 'init-completion)
;;; init-completion.el ends here
