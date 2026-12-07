;;; init-tools.el --- AI (gptel), vterm, Claude Code, WebKit browser, Apple Music & tuner -*- lexical-binding: t; -*-

;; AI chat & inline rewrite inside Emacs (gptel).
(use-package gptel
  :commands (gptel gptel-send gptel-menu gptel-rewrite)
  :custom
  (gptel-default-mode 'markdown-mode)
  :config
  ;; Register backends automatically for any API keys found in your environment.
  ;; Switch backends/models anytime from the gptel menu (Cmd+Shift+I).
  (when (getenv "ANTHROPIC_API_KEY")
    (let ((backend (gptel-make-anthropic "Claude"
                     :stream t
                     :key (lambda () (getenv "ANTHROPIC_API_KEY")))))
      (setq gptel-backend backend
            gptel-model (car (gptel-backend-models backend)))))
  (when (getenv "GEMINI_API_KEY")
    (let ((backend (gptel-make-gemini "Gemini"
                     :stream t
                     :key (lambda () (getenv "GEMINI_API_KEY")))))
      (unless (getenv "ANTHROPIC_API_KEY")
        (setq gptel-backend backend
              gptel-model (car (gptel-backend-models backend))))))
  ;; If you have OPENAI_API_KEY set, gptel's default OpenAI backend uses it automatically.
  ;; If you run local models with Ollama, uncomment this line:
  ;; (gptel-make-ollama "Ollama" :host "localhost:11434" :stream t :models '(llama3.2))
  )

;; Unified AI coding agent interface (`ai-code`), backed by Antigravity CLI (`agy`) in vterm.
;; - `C-c a` or `Option+Space a c`: open transient menu (change region, ask, jump to session)
;; - `Option+Space o a` or `Option+Space a g`: launch Antigravity CLI in a right-hand split pane
(use-package ai-code
  :commands (ai-code-menu
             ai-code-antigravity-cli
             ai-code-antigravity-cli-switch-to-buffer
             ai-code-antigravity-cli-resume)
  :config
  (setq ai-code-backends-infra-terminal-backend 'vterm
        ai-code-backends-infra-window-side 'right
        auto-revert-interval 1)
  (ai-code-set-backend 'antigravity))

(defun my/open-antigravity (&optional arg)
  "Launch or focus the Antigravity CLI (`agy') session via `ai-code'."
  (interactive "P")
  (require 'ai-code)
  (ai-code-antigravity-cli arg))

;; Start Emacs server in GUI sessions so `emacsclient` (e.g. from `agy` Ctrl+G) opens here.
(when (display-graphic-p)
  (require 'server)
  (unless (server-running-p)
    (server-start)))

;; Real C-backed terminal emulator (vterm) for full-speed zsh and TUI tools (claude, htop, lazygit).
(use-package vterm
  :commands (vterm vterm-other-window)
  :custom
  (vterm-always-compile-module t)
  (vterm-shell "/bin/zsh")
  (vterm-max-scrollback 10000)
  (vterm-timer-delay 0.01)
  (vterm-kill-buffer-on-exit t)
  :bind (:map vterm-mode-map
              ("s-v"        . vterm-yank)
              ("s-k"        . vterm-clear)
              ("S-<return>" . my/vterm-send-newline))
  :config
  ;; Keep Option+Space leader menu accessible even while focused inside a terminal.
  (add-to-list 'vterm-keymap-exceptions "M-SPC")

  (defun my/vterm-send-newline ()
    "Send Alt+Enter to TUI tools like Claude Code for multi-line input."
    (interactive)
    (vterm-send-string "\e\r"))

  (add-hook 'vterm-mode-hook
            (lambda ()
              (setq-local global-hl-line-mode nil
                          line-spacing 0)
              (hl-line-mode -1)
              (when (bound-and-true-p corfu-mode)
                (corfu-mode -1))
              (when (bound-and-true-p my/relative-line-numbers-mode)
                (my/relative-line-numbers-mode -1))))

  ;; When a vterm process exits inside a split pane, close that pane cleanly if empty.
  (add-hook 'vterm-exit-functions
            (lambda (buf _event)
              (when-let* ((win (get-buffer-window buf)))
                (when (and (not (one-window-p)) (window-live-p win))
                  (delete-window win))))))

(defun my/open-vterm (&optional new)
  "Open a real zsh `vterm' in the current directory (with prefix arg NEW, open a fresh one)."
  (interactive "P")
  (if new
      (vterm t)
    (vterm)))

(defun my/open-claude ()
  "Launch Claude Code TUI inside a dedicated `vterm' split pane in the current project/folder."
  (interactive)
  (let* ((proj (project-current))
         (dir (if proj (project-root proj) default-directory))
         (default-directory (expand-file-name dir))
         (folder (file-name-nondirectory (directory-file-name default-directory)))
         (buf-name (format "*claude:%s*" folder))
         (existing (get-buffer buf-name)))
    (if existing
        (pop-to-buffer existing)
      (let ((vterm-shell (or (executable-find "claude") "claude"))
            (created-split (one-window-p)))
        (when created-split
          (split-window-right)
          (other-window 1))
        (vterm buf-name)))))

;; Built-in WebKit Browser (`xwidget-webkit`) styled with a Catppuccin address bar
;; and familiar macOS browser shortcuts (Cmd+L, Cmd+R, Cmd+T, Cmd+F, Cmd+Left/Right).
(defun my/normalize-url (input)
  "Turn INPUT into a valid URL (local files -> file://, domains -> https://, queries -> Google)."
  (let ((s (string-trim input)))
    (cond
     ((string-empty-p s) "https://www.google.com")
     ((string-match-p "\\`\\(https?\\|file\\)://" s) s)
     ((file-exists-p (expand-file-name s))
      (concat "file://" (expand-file-name s)))
     ((string-match-p "\\`localhost\\(:[0-9]+\\)?\\(/\\|$\\)" s) (concat "http://" s))
     ((and (not (string-match-p "[ \t]" s))
           (string-match-p "\\." s))
      (concat "https://" s))
     (t (concat "https://www.google.com/search?q=" (url-hexify-string s))))))

(defun my/preview-html-in-browser (&optional file)
  "Open FILE (or current HTML/Dired file) inside Emacs's built-in WebKit browser."
  (interactive)
  (require 'xwidget)
  (let* ((path (or file
                   (when (derived-mode-p 'dired-mode)
                     (dired-get-file-for-visit))
                   buffer-file-name)))
    (if (not (and path (file-regular-p path)))
        (user-error "No local file to open in browser")
      (let* ((url (concat "file://" (expand-file-name path)))
             (existing-buf
              (seq-find
               (lambda (b)
                 (with-current-buffer b
                   (and (derived-mode-p 'xwidget-webkit-mode)
                        (when-let* ((xw (ignore-errors (xwidget-webkit-current-session))))
                          (string= (ignore-errors (xwidget-webkit-uri xw)) url)))))
               (buffer-list))))
        (if existing-buf
            (progn
              (pop-to-buffer existing-buf)
              (xwidget-webkit-reload))
          (let ((created-split (one-window-p)))
            (when created-split
              (split-window-right)
              (other-window 1))
            (xwidget-webkit-browse-url url t)))))))

;; Live-reload any open WebKit preview tab automatically when saving an .html file.
(defun my/html-live-reload-webkit ()
  "Reload any WebKit buffer previewing the just-saved HTML file."
  (when (and buffer-file-name
             (string-match-p "\\.html?\\'" buffer-file-name)
             (featurep 'xwidget))
    (let ((url (concat "file://" (expand-file-name buffer-file-name))))
      (dolist (b (buffer-list))
        (with-current-buffer b
          (when (derived-mode-p 'xwidget-webkit-mode)
            (when-let* ((xw (ignore-errors (xwidget-webkit-current-session))))
              (when (string= (ignore-errors (xwidget-webkit-uri xw)) url)
                (xwidget-webkit-reload)))))))))

(add-hook 'after-save-hook #'my/html-live-reload-webkit)

(defun my/open-browser (&optional new-tab)
  "Open a URL or Google search in Emacs's built-in WebKit browser.
With NEW-TAB non-nil (e.g. `Cmd+T' or `+' in WebKit), open the webpage in a
new top-level `tab-bar' tab."
  (interactive "P")
  (require 'xwidget)
  (let* ((default (when (and (not new-tab) (derived-mode-p 'xwidget-webkit-mode))
                    (ignore-errors (xwidget-webkit-uri (xwidget-webkit-current-session)))))
         (input (read-string "URL or search: " default))
         (url (my/normalize-url input)))
    (if new-tab
        (progn
          (when (bound-and-true-p tab-bar-mode)
            (let ((tab-bar-new-tab-choice t))
              (tab-bar-new-tab)))
          (xwidget-webkit-browse-url url t))
      (let ((created-split (and (not (derived-mode-p 'xwidget-webkit-mode))
                                (one-window-p))))
        (when created-split
          (split-window-right)
          (other-window 1))
        (xwidget-webkit-browse-url url nil)))))

(defun my/webkit-new-tab ()
  "Open a new WebKit webpage in a new top-level `tab-bar' tab."
  (interactive)
  (my/open-browser t))

(defun my/webkit-goto ()
  "Navigate current WebKit tab to a URL or Google search."
  (interactive)
  (my/open-browser nil))

(defun my/webkit-copy-url ()
  "Copy the current WebKit page URL to clipboard."
  (interactive)
  (when-let* ((xw (xwidget-webkit-current-session))
              (url (xwidget-webkit-uri xw)))
    (kill-new url)
    (message "Copied URL: %s" url)))

(use-package xwidget
  :ensure nil
  :defer t
  :custom
  (xwidget-webkit-buffer-name-format "%T")
  (xwidget-webkit-cookie-file (expand-file-name "var/webkit-cookies.txt" user-emacs-directory))
  :bind (:map xwidget-webkit-mode-map
              ("s-l"       . my/webkit-goto)
              ("s-r"       . xwidget-webkit-reload)
              ("s-t"       . my/webkit-new-tab)
              ("s-f"       . xwidget-webkit-isearch-mode)
              ("s-c"       . xwidget-webkit-copy-selection-as-kill)
              ("s-y"       . my/webkit-copy-url)
              ("s-="       . xwidget-webkit-zoom-in)
              ("s-+"       . xwidget-webkit-zoom-in)
              ("s--"       . xwidget-webkit-zoom-out)
              ("s-<left>"  . xwidget-webkit-back)
              ("s-<right>" . xwidget-webkit-forward))
  :config
  (defun my/webkit-header-button (label cmd help &optional face)
    "Build a clickable header-line button for the WebKit address bar."
    (let ((map (make-sparse-keymap)))
      (define-key map [header-line mouse-1] cmd)
      (propertize label
                  'face (or face `(:foreground ,(catppuccin-color 'subtext1)))
                  'mouse-face `(:foreground ,(catppuccin-color 'blue) :weight bold)
                  'local-map map
                  'help-echo help)))

  (defun my/webkit-header-line ()
    "Render a sleek Catppuccin browser toolbar & URL bar in header-line."
    (let* ((xw (ignore-errors (xwidget-webkit-current-session)))
           (url (or (and xw (ignore-errors (xwidget-webkit-uri xw))) ""))
           (edit-on (bound-and-true-p xwidget-webkit-edit-mode))
           (max-url (max 24 (- (window-total-width) 26)))
           (short-url (truncate-string-to-width url max-url nil nil "…"))
           (url-pill (my/webkit-header-button
                      (concat "  " short-url "  ")
                      #'my/webkit-goto
                      "Click or press Cmd+L to enter URL / search"
                      `(:background ,(catppuccin-color 'base)
                        :foreground ,(catppuccin-color 'blue))))
           (mode-pill (my/webkit-header-button
                       (if edit-on " [INPUT] " " [NAV] ")
                       #'xwidget-webkit-edit-mode
                       "Click or press 'e' to toggle webpage typing vs navigation"
                       (if edit-on
                           `(:foreground ,(catppuccin-color 'peach) :weight bold)
                         `(:foreground ,(catppuccin-color 'overlay1))))))
      (concat
       " "
       (my/webkit-header-button " ← " #'xwidget-webkit-back "Back (Cmd+Left)")
       (my/webkit-header-button " → " #'xwidget-webkit-forward "Forward (Cmd+Right)")
       (my/webkit-header-button " ↻ " #'xwidget-webkit-reload "Reload (Cmd+R)")
       " "
       url-pill
       " "
       mode-pill
       (my/webkit-header-button " + " #'my/webkit-new-tab "New tab (Cmd+T)"))))

  (add-hook 'xwidget-webkit-mode-hook
            (lambda ()
              (setq-local global-hl-line-mode nil
                          cursor-type nil
                          line-spacing 0
                          header-line-format '(:eval (my/webkit-header-line)))
              (hl-line-mode -1)
              (when (bound-and-true-p corfu-mode)
                (corfu-mode -1))
              (when (bound-and-true-p my/relative-line-numbers-mode)
                (my/relative-line-numbers-mode -1))
              (when-let* ((win (get-buffer-window (current-buffer))))
                (set-window-fringes win 0 0)))))

;; Apple Music player module (progress bar, synced lyrics, playlists & status bar).
(require 'apple-music)

;; Real-time microphone musical pitch checker & tuner.
(use-package pitch-checker
  :ensure nil
  :load-path "~/Code/project/emacs-pitch-checker"
  :commands (pitch-checker
             pitch-checker-mode-line-mode
             pitch-checker-analyze-file
             pitch-checker-insert-note
             pitch-checker-select-device
             pitch-checker-stop))

(provide 'init-tools)
;;; init-tools.el ends here
