;;; init-tabs.el --- Frame-level equal-width tab-bar & independent split panes -*- lexical-binding: t; -*-

;; Safari / iTerm2-style frame-level tabs (built-in tab-bar):
;; - Split panes (Cmd+D, Cmd+Shift+D, Cmd+\, Cmd+|, M-&, Claude, WebKit, Apple Music)
;;   live INSIDE the active tab instead of splitting outside the tab bar.
;; - Completely hidden (0px) when there is only 1 tab (`tab-bar-show 1`).
;; - Automatically appears on 2+ tabs (Cmd+T), spanning 100% of the frame width
;;   on a single line with all tabs sharing horizontal space equally.

(defvar-local my/ephemeral-untitled-p nil
  "Non-nil for auto-created empty `*untitled*' pane/tab buffers.")

(defun my/make-independent-buffer (&optional dir in-vterm)
  "Create a fresh independent buffer for a new split pane or tab.
If IN-VTERM is non-nil (or the current buffer is `vterm-mode'), open a fresh
independent `vterm' shell in DIR; otherwise create a unique `*untitled*' buffer
inheriting DIR so file/project commands stay in the current folder."
  (let ((dir (or dir default-directory)))
    (if (and (or in-vterm (derived-mode-p 'vterm-mode))
             (fboundp 'vterm))
        (let ((default-directory dir))
          (vterm (generate-new-buffer-name "*vterm*")))
      (let ((buf (generate-new-buffer "*untitled*")))
        (with-current-buffer buf
          (setq-local default-directory dir
                      my/ephemeral-untitled-p t))
        buf))))

(defun my/split-right-and-follow ()
  "Split window side-by-side and open a fresh independent buffer in the new pane."
  (interactive)
  (let ((dir default-directory)
        (in-vterm (derived-mode-p 'vterm-mode)))
    (split-window-right)
    (other-window 1)
    (switch-to-buffer (my/make-independent-buffer dir in-vterm))))

(defun my/split-below-and-follow ()
  "Split window top/bottom and open a fresh independent buffer in the new pane."
  (interactive)
  (let ((dir default-directory)
        (in-vterm (derived-mode-p 'vterm-mode)))
    (split-window-below)
    (other-window 1)
    (switch-to-buffer (my/make-independent-buffer dir in-vterm))))

(defun my/tab-bar--buffer-visible-in-other-tab-p (buf &optional exclude-tab)
  "Return non-nil if BUF is displayed in any inactive tab (other than EXCLUDE-TAB)."
  (when (and (buffer-live-p buf) (bound-and-true-p tab-bar-mode))
    (let ((bname (buffer-name buf)))
      (seq-some
       (lambda (tab)
         (and (not (eq tab exclude-tab))
              (not (eq (car tab) 'current-tab))
              (when-let* ((ws (alist-get 'ws tab)))
                (member bname (window-state-buffers ws)))))
       (funcall tab-bar-tabs-function)))))

(defun my/tab-bar--buffer-visible-elsewhere-p (buf &optional exclude-win)
  "Return non-nil if BUF is shown in another pane of this tab or any other tab."
  (when (buffer-live-p buf)
    (or (seq-some (lambda (w)
                    (and (not (eq w exclude-win))
                         (eq (window-buffer w) buf)))
                  (window-list nil 'no-minibuf))
        (my/tab-bar--buffer-visible-in-other-tab-p buf))))

(defun my/tab-bar--buffer-visible-anywhere-p (buf)
  "Return non-nil if BUF is displayed in any window of any tab."
  (my/tab-bar--buffer-visible-elsewhere-p buf nil))

(defun my/tab-bar--reap-empty-untitled (&rest _args)
  "Automatically kill untouched empty `*untitled*' buffers once no longer displayed."
  (dolist (buf (buffer-list))
    (when (and (buffer-live-p buf)
               (buffer-local-value 'my/ephemeral-untitled-p buf)
               (= (buffer-size buf) 0)
               (not (buffer-file-name buf))
               (not (my/tab-bar--buffer-visible-anywhere-p buf)))
      (kill-buffer buf))))

(add-hook 'window-buffer-change-functions #'my/tab-bar--reap-empty-untitled)

(defvar my/tab-bar--closing-with-cleanup nil
  "Internal guard to avoid double buffer cleanup when closing tabs.")

(defun my/close-tab-or-pane ()
  "Close the current split pane or tab, killing its buffer if unused elsewhere.
- If the buffer is not shown in any other pane or tab (and isn't `*scratch*'),
  kill it (prompting if unsaved or running a process like `*Async Shell Command*`).
- If the buffer is still open in another pane/tab, close only this pane/tab."
  (interactive)
  (let* ((win (selected-window))
         (buf (window-buffer win))
         (keep-buf-p (or (equal (buffer-name buf) "*scratch*")
                         (my/tab-bar--buffer-visible-elsewhere-p buf win)))
         (has-splits (not (one-window-p)))
         (has-tabs (and (bound-and-true-p tab-bar-mode)
                        (> (length (funcall tab-bar-tabs-function)) 1))))
    (if (not (or has-splits has-tabs))
        ;; Last pane of the last tab: just kill the buffer.
        (kill-buffer buf)
      ;; Kill exclusive buffer first; if user cancels (unsaved/running process), abort.
      (when (or keep-buf-p (kill-buffer buf))
        (cond
         (has-splits
          (when (and (window-live-p win) (not (one-window-p)))
            (delete-window win)))
         (has-tabs
          (let ((my/tab-bar--closing-with-cleanup t))
            (tab-bar-close-tab))))))))

(defface my/tab-bar-sep-face
  '((t :inherit tab-bar))
  "Subtle 1px vertical separator between equal-width tabs.")

(defface my/tab-bar-modified-face
  '((t :inherit warning :weight bold))
  "Face for the unsaved-changes dot indicator on a tab.")

(defface my/tab-bar-close-highlight
  '((t :inherit warning))
  "Hover face for the tab close `×` button.")

(use-package tab-bar
  :ensure nil
  :after nerd-icons
  :custom
  (tab-bar-show 1)
  (tab-bar-auto-width nil)
  (tab-bar-close-button-show t)
  (tab-bar-tab-hints nil)
  (tab-bar-tab-name-function #'tab-bar-tab-name-current-with-count)
  (tab-bar-new-tab-choice #'my/make-independent-buffer)
  (tab-bar-close-tab-select 'recent)
  :config
  (setq x-underline-at-descent-line t
        tab-bar-separator ""
        tab-bar-close-button (propertize " × " 'close-tab t))

  (defun my/tab-bar--tab-buffer (tab)
    "Return the primary live buffer represented by TAB, if any."
    (if (eq (car tab) 'current-tab)
        (window-buffer (or (minibuffer-selected-window)
                           (and (window-minibuffer-p) (get-mru-window))
                           (selected-window)))
      (let* ((raw-name (or (alist-get 'name tab) ""))
             (base-name (replace-regexp-in-string " ([0-9]+)\\'" "" raw-name)))
        (or (get-buffer base-name)
            (when-let* ((ws (alist-get 'ws tab))
                        (bname (car (window-state-buffers ws))))
              (get-buffer bname))))))

  (defun my/tab-bar--tab-modified-p (tab)
    "Return non-nil if any file-visiting buffer displayed inside TAB is modified."
    (let ((bufs (if (eq (car tab) 'current-tab)
                    (mapcar #'window-buffer (window-list nil 'no-minibuf))
                  (when-let* ((ws (alist-get 'ws tab)))
                    (delq nil (mapcar #'get-buffer (window-state-buffers ws)))))))
      (seq-some (lambda (b)
                  (and (buffer-live-p b)
                       (buffer-file-name b)
                       (buffer-modified-p b)))
                bufs)))

  (defun my/tab-bar-buffer-icon (buf)
    "Return a crisp Nerd Font icon for BUF."
    (if (buffer-live-p buf)
        (with-current-buffer buf
          (let ((icon (nerd-icons-icon-for-buffer :height 0.95)))
            (if (stringp icon) (concat icon " ") "")))
      ""))

  (defun my/tab-bar--str-px (str face)
    "Return exact rendered pixel width of STR with fallback FACE."
    (if (string-empty-p str)
        0
      (let ((s (copy-sequence str)))
        (add-face-text-property 0 (length s) face t s)
        (string-pixel-width s))))

  (defun my/tab-bar--fit-text-px (text max-px face)
    "Truncate TEXT with `…' so its pixel width with FACE is <= MAX-PX."
    (cond
     ((or (<= max-px 0) (string-empty-p text)) "")
     ((<= (my/tab-bar--str-px text face) max-px) text)
     ((> (my/tab-bar--str-px "…" face) max-px) "")
     (t
      (let ((lo 0)
            (hi (length text)))
        (while (< lo hi)
          (let* ((mid (/ (+ lo hi 1) 2))
                 (cand (concat (substring text 0 mid) "…")))
            (if (<= (my/tab-bar--str-px cand face) max-px)
                (setq lo mid)
              (setq hi (1- mid)))))
        (concat (substring text 0 lo) "…")))))

  (defun my/tab-bar-format-equal-tab (tab tab-px face selected-p)
    "Render TAB as a clickable equal-width label strictly fitting TAB-PX."
    (let* ((raw-name (or (alist-get 'name tab) ""))
           (buf (my/tab-bar--tab-buffer tab))
           (modified-p (my/tab-bar--tab-modified-p tab))
           (body-props (if selected-p
                           '(help-echo "Current tab")
                         '(mouse-face tab-bar-tab-highlight
                           help-echo "Click to select tab"))))
      (if (display-graphic-p)
          ;; Exact pixel measurement using Emacs's native C `string-pixel-width'
          ;; (cached per frame in `my/tab-bar-format-tabs'), preventing any wrapping
          ;; even when dozens of tabs are open.
          (let* ((close-str (cond
                             ((>= tab-px 100) " × ")
                             ((and selected-p (>= tab-px 44)) "× ")
                             (t "")))
                 (close-btn (if (string-empty-p close-str)
                                ""
                              (propertize close-str
                                          'close-tab t
                                          'face face
                                          'mouse-face 'my/tab-bar-close-highlight
                                          'help-echo "Click to close tab")))
                 (close-px (if (string-empty-p close-btn) 0 (string-pixel-width close-btn)))
                 (_ (when (> close-px tab-px)
                      (setq close-btn "" close-px 0)))
                 (dot (if modified-p (propertize " ●" 'face 'my/tab-bar-modified-face) ""))
                 (dot-px (my/tab-bar--str-px dot face))
                 (_ (when (> (+ close-px dot-px) tab-px)
                      (setq dot "" dot-px 0)))
                 (raw-icon (if (bufferp buf) (my/tab-bar-buffer-icon buf) ""))
                 (raw-icon-px (my/tab-bar--str-px raw-icon face))
                 (bare-icon (string-trim-right raw-icon))
                 (bare-icon-px (my/tab-bar--str-px bare-icon face))
                 (icon-only-p (and (not (string-empty-p bare-icon))
                                   (< tab-px 60)
                                   (<= (+ bare-icon-px close-px dot-px 2) tab-px)))
                 (icon (cond
                        (icon-only-p bare-icon)
                        ((and (not (string-empty-p raw-icon))
                              (>= tab-px 60)
                              (>= (- tab-px close-px dot-px raw-icon-px) 18))
                         raw-icon)
                        (t "")))
                 (icon-px (my/tab-bar--str-px icon face))
                 (side-pad (if (>= tab-px 48) 6 2))
                 (name-budget (if icon-only-p
                                  0
                                (max 0 (- tab-px close-px icon-px dot-px side-pad))))
                 (fit-name (my/tab-bar--fit-text-px raw-name name-budget face))
                 (center (concat icon (propertize fit-name 'face face) dot))
                 (_ (add-face-text-property 0 (length center) face t center))
                 (center-px (if (string-empty-p center) 0 (string-pixel-width center))))
            (if (> (+ center-px close-px) tab-px)
                (let ((fallback (propertize " "
                                            'display `(space :width (,(max 1 tab-px)))
                                            'face face)))
                  (add-text-properties 0 (length fallback) body-props fallback)
                  fallback)
              (let* ((avail-px (max 0 (- tab-px center-px close-px)))
                     (ideal-left (/ (- tab-px center-px) 2))
                     (left-px (max 0 (min ideal-left avail-px)))
                     (right-px (max 0 (- avail-px left-px)))
                     (lpad (if (> left-px 0)
                               (propertize " " 'display `(space :width (,left-px)) 'face face)
                             ""))
                     (rpad (if (> right-px 0)
                               (propertize " " 'display `(space :width (,right-px)) 'face face)
                             ""))
                     (body (concat lpad center rpad)))
                (when (> (length body) 0)
                  (add-text-properties 0 (length body) body-props body))
                (concat body close-btn))))
        ;; Terminal / batch fallback using character columns.
        (let* ((close-str (cond
                           ((>= tab-px 12) " × ")
                           ((and selected-p (>= tab-px 5)) "×")
                           (t "")))
               (close-btn (if (string-empty-p close-str)
                              ""
                            (propertize close-str
                                        'close-tab t
                                        'face face
                                        'mouse-face 'my/tab-bar-close-highlight
                                        'help-echo "Click to close tab")))
               (close-len (string-width close-btn))
               (dot (if (and modified-p (>= (- tab-px close-len) 5))
                        (propertize " ●" 'face 'my/tab-bar-modified-face)
                      ""))
               (dot-len (string-width dot))
               (max-name (max 0 (- tab-px close-len dot-len (if (>= tab-px 8) 2 0))))
               (fit-name (if (> max-name 0)
                             (truncate-string-to-width raw-name max-name nil nil "…")
                           ""))
               (center (concat (propertize fit-name 'face face) dot))
               (avail (max 0 (- tab-px (string-width center) close-len)))
               (lpad (make-string (/ avail 2) ?\s))
               (rpad (make-string (- avail (/ avail 2)) ?\s))
               (body (propertize (concat lpad center rpad) 'face face)))
          (when (> (length body) 0)
            (add-text-properties 0 (length body) body-props body))
          (concat body close-btn)))))

  (defun my/tab-bar-format-tabs ()
    "Render equal-width frame tabs spanning 100% of the frame width on a single line."
    (let* ((tabs (funcall tab-bar-tabs-function))
           (count (length tabs)))
      (when (> count 0)
        (let* ((gui-p (display-graphic-p))
               (total (if gui-p (frame-inner-width) (frame-width)))
               (cw (if gui-p (frame-char-width) 1))
               (flavor (bound-and-true-p catppuccin-flavor))
               (font (bound-and-true-p my/current-font))
               (tab-sigs (mapcar (lambda (tab)
                                   (list (eq (car tab) 'current-tab)
                                         (alist-get 'name tab)
                                         (my/tab-bar--tab-buffer tab)
                                         (my/tab-bar--tab-modified-p tab)
                                         (alist-get 'binding tab)
                                         (alist-get 'close-binding tab)))
                                 tabs))
               (cache-key (list tab-sigs total cw flavor font))
               (cached (frame-parameter nil 'my-tab-bar-cache)))
          (if (equal (car cached) cache-key)
              (cdr cached)
            (let* ((sep (if gui-p
                            (propertize " " 'display '(space :width (1)) 'face 'my/tab-bar-sep-face)
                          (propertize "│" 'face 'my/tab-bar-sep-face)))
                   (sep-px (if gui-p (max 1 (string-pixel-width sep)) 1))
                   ;; Keep a small right safety margin in GUI mode so subpixel rounding
                   ;; across many tabs never triggers a second tab-bar line.
                   (margin (if gui-p 4 0))
                   (usable (max count (- total (* sep-px (1- count)) margin)))
                   (base-w (/ usable count))
                   (rem (% usable count))
                   (items nil)
                   (idx 0))
              (dolist (tab tabs)
                (let* ((i (1+ idx))
                       (selected-p (eq (car tab) 'current-tab))
                       (face (if selected-p 'tab-bar-tab 'tab-bar-tab-inactive))
                       (w (+ base-w (if (< idx rem) 1 0)))
                       (label (my/tab-bar-format-equal-tab tab w face selected-p))
                       (help (or (alist-get 'name tab) "")))
                  (when (> i 1)
                    (push `(,(intern (format "sep-%d" i)) menu-item ,sep ignore) items))
                  (if selected-p
                      (push `(current-tab menu-item ,label ignore :help ,help) items)
                    (push `(,(intern (format "tab-%d" i))
                            menu-item ,label ,(alist-get 'binding tab) :help ,help)
                          items))
                  (when-let* ((close-bind (alist-get 'close-binding tab)))
                    (push `(,(if selected-p 'C-current-tab (intern (format "C-tab-%d" i)))
                            menu-item "" ,close-bind)
                          items))
                  (setq idx (1+ idx))))
              (let ((res (nreverse items)))
                (set-frame-parameter nil 'my-tab-bar-cache (cons cache-key res))
                res)))))))

  (defun my/tab-bar-select-nth (n)
    "Switch to the N-th tab (1-indexed) if it exists."
    (when (<= n (length (funcall tab-bar-tabs-function)))
      (tab-bar-select-tab n)))

  ;; Closing a whole tab (via `Cmd+Shift+W' or clicking `×') also kills buffers
  ;; that were exclusive to that tab so closed tabs don't pile up in `Cmd+B'.
  (defun my/tab-bar--close-tab-cleanup (orig-fn &optional tab-number to-number)
    (if my/tab-bar--closing-with-cleanup
        (funcall orig-fn tab-number to-number)
      (let* ((tabs (funcall tab-bar-tabs-function))
             (target (if tab-number
                         (nth (1- tab-number) tabs)
                       (tab-bar--current-tab-find tabs)))
             (bufs (when target
                     (if (eq (car target) 'current-tab)
                         (delete-dups (mapcar #'window-buffer (window-list nil 'no-minibuf)))
                       (when-let* ((ws (alist-get 'ws target)))
                         (delete-dups (delq nil (mapcar #'get-buffer (window-state-buffers ws)))))))))
        (funcall orig-fn tab-number to-number)
        (dolist (buf bufs)
          (when (and (buffer-live-p buf)
                     (not (equal (buffer-name buf) "*scratch*"))
                     (not (my/tab-bar--buffer-visible-anywhere-p buf)))
            (kill-buffer buf))))))
  (advice-add #'tab-bar-close-tab :around #'my/tab-bar--close-tab-cleanup)

  ;; Async shell commands (`M-&`) take one whole dedicated tab (focused immediately,
  ;; so `Cmd+W` / `C-c C-c` work right away without switching panes), while one-time
  ;; synchronous shell commands (`M-!`) keep their separated output pane.
  (add-to-list 'display-buffer-alist
               '("\\`\\*Async Shell Command\\*"
                 (display-buffer-in-tab)
                 (reusable-frames . visible)))

  (setq tab-bar-format '(my/tab-bar-format-tabs))
  (tab-bar-mode 1)
  (my/style-ui-faces))

(provide 'init-tabs)
;;; init-tabs.el ends here
