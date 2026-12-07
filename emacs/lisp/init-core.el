;;; init-core.el --- Startup, paths & package management -*- lexical-binding: t; -*-

;; Restore a responsive GC threshold once Emacs has finished loading.
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold (* 16 1024 1024)
                  gc-cons-percentage 0.1)))

;; Ensure Homebrew, LLVM & user-local tools (rg, fd, gls, git, clangd, agy) are always discoverable.
(dolist (dir (list (expand-file-name "~/.local/bin")
                   "/opt/homebrew/opt/llvm/bin"
                   "/opt/homebrew/bin"))
  (when (file-directory-p dir)
    (add-to-list 'exec-path dir)
    (unless (string-match-p (regexp-quote dir) (or (getenv "PATH") ""))
      (setenv "PATH" (concat dir ":" (getenv "PATH"))))))

;; Keep Emacs's auto-generated settings out of init.el.
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file 'noerror 'nomessage))

;; Keep backup and autosave files tidy inside ~/.emacs.d/var/ instead of
;; cluttering your project folders with `file~` or `#file#` files.
(let ((var-dir (expand-file-name "var/" user-emacs-directory)))
  (make-directory (expand-file-name "backups/" var-dir) t)
  (make-directory (expand-file-name "auto-saves/" var-dir) t)
  (setq backup-directory-alist `(("." . ,(expand-file-name "backups/" var-dir)))
        auto-save-file-name-transforms `((".*" ,(expand-file-name "auto-saves/" var-dir) t))
        create-lockfiles nil
        delete-old-versions t
        kept-new-versions 6
        kept-old-versions 2
        version-control t))

;; Configure package repositories (GNU ELPA, NonGNU ELPA, MELPA) and use-package.
(require 'package)
(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/")))
(package-initialize)
(unless package-archive-contents
  (package-refresh-contents))

(require 'use-package)
(setq use-package-always-ensure t)

;; Inherit PATH and API keys from your macOS login shell when launched as a GUI app.
(use-package exec-path-from-shell
  :if (and (eq system-type 'darwin) (display-graphic-p))
  :custom
  (exec-path-from-shell-arguments '("-l"))
  (exec-path-from-shell-variables
   '("PATH" "MANPATH" "OPENAI_API_KEY" "ANTHROPIC_API_KEY" "GEMINI_API_KEY"))
  :config
  (exec-path-from-shell-initialize))

(provide 'init-core)
;;; init-core.el ends here
