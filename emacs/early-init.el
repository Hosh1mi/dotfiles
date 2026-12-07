;;; early-init.el --- Fast startup and clean UI before frame creation -*- lexical-binding: t; -*-

;; Speed up startup by raising the garbage collection threshold temporarily.
;; It is restored to a normal value in `emacs-startup-hook` inside init.el.
(setq gc-cons-threshold (* 100 1024 1024)
      gc-cons-percentage 0.6)

;; Silence harmless background native-compilation warnings from third-party packages
;; so Emacs never pops up `*Warnings*` or `*Async-native-compile-log*` over your work.
(setq native-comp-async-report-warnings-errors 'silent
      warning-minimum-level :error)

;; Prevent premature frame resizing when fonts/bars change during startup.
(setq frame-inhibit-implied-resize t)

;; Configure the initial window before it is painted (avoids visual flicker).
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars . nil) default-frame-alist)
(push '(horizontal-scroll-bars . nil) default-frame-alist)
(push '(width . 120) default-frame-alist)
(push '(height . 40) default-frame-alist)
(push '(internal-border-width . 0) default-frame-alist)
(push '(font . "Iosevka-15.5") default-frame-alist)

;; Enable Retina thin-stroke font smoothing on macOS (matches iTerm2 / Xcode crispness).
(when (eq system-type 'darwin)
  (setq ns-use-thin-smoothing t)
  (push '(ns-transparent-titlebar . t) default-frame-alist)
  (push '(ns-appearance . dark) default-frame-alist))

;; Disable the default splash screen (*scratch* is populated with fastfetch in init.el).
(setq inhibit-startup-screen t
      inhibit-startup-message t
      inhibit-startup-echo-area-message user-login-name
      initial-major-mode 'fundamental-mode
      initial-scratch-message nil)

;;; early-init.el ends here
