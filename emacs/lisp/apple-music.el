;;; apple-music.el --- Catppuccin Apple Music player, progress bar, playlists & synced lyrics -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'seq)
(require 'subr-x)
(require 'url)

(defvar my/music--state nil
  "Plist of current Apple Music state (:state :title :artist :album :pos :dur :vol).")
(defvar my/music--status ""
  "Formatted Now Playing widget for the bottom mode-line.")
(defvar my/music--timer nil
  "Background polling timer for Apple Music.")
(defvar my/music--polling nil
  "Guard preventing overlapping osascript polls.")
(defvar my/music--last-error nil
  "Last AppleScript error message, if any.")
(defvar my/music--lyrics-cache (make-hash-table :test #'equal)
  "Cache mapping (TITLE . ARTIST) to (:candidates (...) :index N).")
(defvar my/music--lyrics-fetching (make-hash-table :test #'equal)
  "In-flight LRCLIB requests.")
(defvar my/music--playlists nil
  "Cached list of Apple Music user playlist names.")
(defvar my/music--playlists-fetching nil
  "Guard preventing repeated in-flight playlist fetches.")
(defvar my/music--selected-playlist nil
  "Currently opened playlist name in the content buffer.")
(defvar my/music--playlist-tracks nil
  "List of (DISPLAY . PERSISTENT-ID) tracks in `my/music--selected-playlist'.")
(defvar my/music--view 'lyrics
  "Active view in the content pane: `lyrics' or `playlists'.")
(defvar my/music--follow t
  "When non-nil, keep the highlighted lyric line locked at a fixed vertical row.")
(defvar my/music--programmatic-scroll nil
  "Non-nil while our renderer is positioning the lyrics window.")
(defvar my/music--last-track-key nil
  "Track (TITLE . ARTIST) rendered last, used to re-enable follow on song change.")
(defvar my/music--last-content-key nil
  "Cache key so `*Apple Music: Lyrics*' only re-renders when content actually changes.")

(defconst my/music-player-buffer "*Apple Music*")
(defconst my/music-content-buffer "*Apple Music: Lyrics*")
(defconst my/music-lock-row 5
  "Vertical row index where the active highlighted lyric stays locked.")

;;; ============================================================================
;;; Helpers: Formatting, Icons, Async AppleScript & LRC Parsing
;;; ============================================================================

(defun my/music--color (name fallback)
  "Return Catppuccin color NAME or FALLBACK."
  (if (fboundp 'catppuccin-color)
      (or (catppuccin-color name) fallback)
    fallback))

(defun my/music--icon (name &optional fallback height face)
  "Return monochrome Nerd Font icon NAME with optional HEIGHT and FACE."
  (if (fboundp 'nerd-icons-mdicon)
      (apply #'nerd-icons-mdicon name
             (append (list :height (or height 1.0))
                     (when face (list :face face))))
    (or fallback "")))

(defun my/music--fmt-time (secs)
  "Format integer SECS as MM:SS."
  (let ((s (max 0 (truncate (or secs 0)))))
    (format "%d:%02d" (/ s 60) (% s 60))))

(defun my/music--progress-bar (pos dur width)
  "Render a sleek Catppuccin progress bar of WIDTH chars for POS / DUR."
  (let* ((ratio (if (and dur (> dur 0))
                    (min 1.0 (max 0.0 (/ (float (or pos 0)) (float dur))))
                  0.0))
         (filled (min width (max 0 (round (* ratio width)))))
         (rem (max 0 (- width filled)))
         (left (if (> filled 0) (make-string (max 0 (1- filled)) ?━) ""))
         (right (make-string (if (> filled 0) rem (max 0 (1- width))) ?─)))
    (concat
     (propertize left 'face `(:foreground ,(my/music--color 'mauve "#cba6f7")))
     (propertize "●" 'face `(:foreground ,(my/music--color 'peach "#fab387") :weight bold))
     (propertize right 'face `(:foreground ,(my/music--color 'surface2 "#585b70"))))))

(defun my/music--parse-lrc (lrc-text)
  "Parse timestamped LRC-TEXT into a sorted alist of (SECONDS . LINE)."
  (let ((entries nil))
    (dolist (line (split-string (or lrc-text "") "\n"))
      (let ((rest line)
            (times nil))
        (while (string-match "\\`\\[\\([0-9]+\\):\\([0-9]+\\)\\(?:\\.\\([0-9]+\\)\\)?\\]" rest)
          (let* ((mins (string-to-number (match-string 1 rest)))
                 (secs (string-to-number (match-string 2 rest)))
                 (frac-str (match-string 3 rest))
                 (frac (if frac-str
                           (/ (float (string-to-number frac-str))
                              (expt 10.0 (length frac-str)))
                         0.0)))
            (push (+ (* mins 60.0) secs frac) times)
            (setq rest (substring rest (match-end 0)))))
        (let ((text (string-trim rest)))
          (when (and times (not (string-empty-p text)))
            (dolist (ts times)
              (push (cons ts text) entries))))))
    (sort entries (lambda (a b) (< (car a) (car b))))))

(defun my/music--run-async (script &optional callback)
  "Run AppleScript SCRIPT asynchronously via `osascript' and pass stdout to CALLBACK."
  (when (and (eq system-type 'darwin) (executable-find "osascript"))
    (let ((chunks nil)
          (errbuf (get-buffer-create " *music-stderr*")))
      (with-current-buffer errbuf (erase-buffer))
      (make-process
       :name "emacs-apple-music"
       :command (list "osascript" "-e" script)
       :connection-type 'pipe
       :stderr errbuf
       :noquery t
       :filter (lambda (_p s) (push s chunks))
       :sentinel
       (lambda (p _ev)
         (when (eq (process-status p) 'exit)
           (let ((out (string-trim (apply #'concat (nreverse chunks))))
                 (err (when (buffer-live-p errbuf)
                        (with-current-buffer errbuf (string-trim (buffer-string))))))
             (setq my/music--last-error
                   (when (and (/= (process-exit-status p) 0) err (not (string-empty-p err)))
                     err))
             (when callback (funcall callback out)))))))))

;;; ============================================================================
;;; Synced Lyrics Fetcher (LRCLIB — prefers raw original-language synced lyrics)
;;; ============================================================================

(defun my/music--clean-title (title)
  "Strip trailing `(feat. ...)' / `[...]' from TITLE for cleaner lyrics matching."
  (string-trim
   (replace-regexp-in-string "[ \t]*[([（][^])([（）]*feat\\.?[^])([（）]*[])）]" "" title t)))

(defun my/music--score-lyric-candidate (it title artist dur)
  "Score LRCLIB candidate IT to strongly prefer raw original-language synced lyrics."
  (let* ((synced (alist-get 'syncedLyrics it))
         (plain (alist-get 'plainLyrics it))
         (has-synced (and (stringp synced) (not (string-empty-p (string-trim synced)))))
         (text (if has-synced synced (or plain "")))
         (meta (concat (or title "") " " (or artist "")))
         (cand-dur (or (alist-get 'duration it) 0))
         (score 0))
    (when has-synced (setq score (+ score 50)))
    (when (and dur (> dur 0) (> cand-dur 0) (<= (abs (- cand-dur dur)) 3))
      (setq score (+ score 30)))
    (let ((meta-jp (string-match-p "[ぁ-んァ-ヶ]" meta))
          (meta-kr (string-match-p "[가-힣]" meta))
          (meta-cjk (string-match-p "[一-龥]" meta))
          (txt-jp (string-match-p "[ぁ-んァ-ヶ]" text))
          (txt-kr (string-match-p "[가-힣]" text))
          (txt-cjk (string-match-p "[一-龥]" text))
          (txt-ascii-only (not (string-match-p "[^[:ascii:]]" text))))
      (cond
       (meta-jp
        (if txt-jp (setq score (+ score 90)) (setq score (- score 70)))
        (when txt-ascii-only (setq score (- score 60))))
       (meta-kr
        (if txt-kr (setq score (+ score 90)) (setq score (- score 70)))
        (when txt-ascii-only (setq score (- score 60))))
       (meta-cjk
        (if txt-cjk (setq score (+ score 70)) (setq score (- score 50)))
        (when txt-ascii-only (setq score (- score 50))))))
    (when (string-match-p " / [A-Za-z]\\|\\[Translation\\]\\|(Translation)" text)
      (setq score (- score 40)))
    score))

(defun my/music--candidate-to-entry (it)
  "Convert an LRCLIB JSON alist IT into (:type synced|plain :data ...)."
  (let ((synced (alist-get 'syncedLyrics it))
        (plain (alist-get 'plainLyrics it)))
    (if (and (stringp synced) (not (string-empty-p (string-trim synced))))
        (list :type 'synced :data (my/music--parse-lrc synced))
      (list :type 'plain :data (or plain "")))))

(defun my/music--parse-lrclib-candidates (buf title artist dur)
  "Parse and rank LRCLIB JSON candidates from HTTP response buffer BUF."
  (with-current-buffer buf
    (goto-char (point-min))
    (when (re-search-forward "\r?\n\r?\n" nil t)
      (let* ((json-str (decode-coding-string
                        (buffer-substring-no-properties (point) (point-max))
                        'utf-8))
             (parsed (ignore-errors (json-parse-string json-str :object-type 'alist :array-type 'list))))
        (when (listp parsed)
          (let ((valid (seq-filter
                        (lambda (it)
                          (let ((s (alist-get 'syncedLyrics it))
                                (p (alist-get 'plainLyrics it)))
                            (or (and (stringp s) (not (string-empty-p (string-trim s))))
                                (and (stringp p) (not (string-empty-p (string-trim p)))))))
                        parsed)))
            (mapcar #'my/music--candidate-to-entry
                    (sort valid
                          (lambda (a b)
                            (> (my/music--score-lyric-candidate a title artist dur)
                               (my/music--score-lyric-candidate b title artist dur)))))))))))

(defun my/music--fetch-lyrics (title artist &optional retry-clean)
  "Fetch raw original-language synced/plain lyrics for TITLE and ARTIST from LRCLIB."
  (let ((key (cons title artist))
        (dur (plist-get my/music--state :dur)))
    (unless (or (string-empty-p (or title ""))
                (gethash key my/music--lyrics-cache)
                (and (not retry-clean) (gethash key my/music--lyrics-fetching)))
      (puthash key t my/music--lyrics-fetching)
      (let* ((q-title (if retry-clean (my/music--clean-title title) title))
             (url (format "https://lrclib.net/api/search?track_name=%s&artist_name=%s"
                          (url-hexify-string q-title)
                          (url-hexify-string (or artist ""))))
             (url-request-extra-headers '(("User-Agent" . "Emacs-AppleMusic/1.0"))))
        (condition-case nil
            (url-retrieve
             url
             (lambda (status)
               (let ((cands (unless (plist-get status :error)
                              (my/music--parse-lrclib-candidates (current-buffer) title artist dur))))
                 (kill-buffer (current-buffer))
                 (cond
                  (cands
                   (puthash key (list :candidates cands :index 0) my/music--lyrics-cache)
                   (remhash key my/music--lyrics-fetching)
                   (my/music--render-all))
                  ((and (not retry-clean)
                        (not (string= (my/music--clean-title title) title)))
                   (my/music--fetch-lyrics title artist t))
                  (t
                   (puthash key (list :candidates nil :index 0) my/music--lyrics-cache)
                   (remhash key my/music--lyrics-fetching)
                   (my/music--render-all)))))
             nil t t)
          (error
           (puthash key (list :candidates nil :index 0) my/music--lyrics-cache)
           (remhash key my/music--lyrics-fetching)))))))

(defun my/music-cycle-lyrics ()
  "Cycle through alternate LRCLIB lyric versions for the current track."
  (interactive)
  (when-let* ((st my/music--state)
              (key (cons (plist-get st :title) (plist-get st :artist)))
              (cached (gethash key my/music--lyrics-cache))
              (cands (plist-get cached :candidates)))
    (if (<= (length cands) 1)
        (message "Only 1 lyric version available on LRCLIB for this track.")
      (let ((next-idx (% (1+ (plist-get cached :index)) (length cands))))
        (puthash key (list :candidates cands :index next-idx) my/music--lyrics-cache)
        (my/music--render-all)
        (message "Lyrics version %d / %d" (1+ next-idx) (length cands))))))

;;; ============================================================================
;;; Status Bar Widget & Polling
;;; ============================================================================

(defun my/music--format-modeline (st)
  "Format state plist ST into a compact clickable mode-line widget."
  (if (not st)
      ""
    (let* ((state (plist-get st :state))
           (playing (string= state "playing"))
           (title (plist-get st :title))
           (artist (plist-get st :artist))
           (pos (plist-get st :pos))
           (dur (plist-get st :dur))
           (icon (if playing "♫" "❚❚"))
           (label (if (string-empty-p artist) title (format "%s — %s" title artist)))
           (short (truncate-string-to-width label 28 nil nil "…"))
           (time-str (if (and dur (> dur 0))
                         (format " %s/%s" (my/music--fmt-time pos) (my/music--fmt-time dur))
                       ""))
           (face (if playing
                     `(:foreground ,(my/music--color 'mauve "#cba6f7"))
                   `(:foreground ,(my/music--color 'overlay1 "#7f849c"))))
           (time-face `(:foreground ,(my/music--color 'overlay0 "#6c7086")))
           (map (make-sparse-keymap)))
      (define-key map [mode-line mouse-1] #'my/music-open-player)
      (define-key map [mode-line mouse-3] #'my/music-play-pause)
      (concat
       (propertize (format "%s %s" icon short)
                   'face face
                   'local-map map
                   'mouse-face `(:foreground ,(my/music--color 'pink "#f5c2e7") :weight bold)
                   'help-echo (format "%s (%s)\nLeft-click: Open Player | Right-click: Play/Pause" label state))
       (propertize time-str 'face time-face 'local-map map)))))

(defun my/music--player-visible-p ()
  "Return non-nil if either Apple Music pane is currently visible."
  (or (when-let* ((b (get-buffer my/music-player-buffer))) (get-buffer-window b t))
      (when-let* ((b (get-buffer my/music-content-buffer))) (get-buffer-window b t))))

(defun my/music--parse-state (raw)
  "Parse AppleScript output RAW into a plist or nil."
  (unless (or (string-empty-p raw) (string= raw "off"))
    (pcase (split-string raw "|||" nil)
      (`(,state ,title ,artist ,album ,pos ,dur ,shuffle ,repeat)
       (list :state state
             :title title
             :artist artist
             :album album
             :pos (string-to-number pos)
             :dur (string-to-number dur)
             :shuffle (string= shuffle "true")
             :repeat repeat))
      (_ nil))))

(defun my/music-refresh ()
  "Asynchronously poll Apple Music (only if Music.app is already running)."
  (interactive)
  (unless my/music--polling
    (setq my/music--polling t)
    (my/music--run-async
     "if application \"Music\" is running then
        tell application \"Music\"
          if player state is not stopped then
            set t to current track
            return (player state as string) & \"|||\" & (name of t) & \"|||\" & (artist of t) & \"|||\" & (album of t) & \"|||\" & ((player position) as integer) & \"|||\" & ((duration of t) as integer) & \"|||\" & (shuffle enabled as string) & \"|||\" & (song repeat as string)
          end if
        end tell
      end if
      return \"off\""
     (lambda (out)
       (setq my/music--polling nil)
       (let* ((st (my/music--parse-state out))
              (tkey (and st (cons (plist-get st :title) (plist-get st :artist)))))
         ;; Automatically re-enable lyric follow when a new track starts.
         (when (and tkey (not (equal tkey my/music--last-track-key)))
           (setq my/music--last-track-key tkey
                 my/music--follow t))
         (setq my/music--state st
               my/music--status (my/music--format-modeline st))
         (when (my/music--player-visible-p)
           (when st
             (my/music--fetch-lyrics (plist-get st :title) (plist-get st :artist)))
           (my/music--render-all))
         (force-mode-line-update t))))))

(defun my/music--schedule-tick ()
  "Poll every 1.5s when player panes are visible, otherwise every 5s."
  (when (timerp my/music--timer)
    (cancel-timer my/music--timer))
  (let ((delay (if (my/music--player-visible-p) 1.5 5.0)))
    (setq my/music--timer
          (run-with-timer delay nil
                          (lambda ()
                            (my/music-refresh)
                            (my/music--schedule-tick))))))

;;; ============================================================================
;;; Playback & Library Controls
;;; ============================================================================

(defun my/music--control (cmd &optional msg)
  "Send AppleScript CMD to Music.app, echo MSG, and refresh immediately."
  (my/music--run-async
   (format "tell application \"Music\" to %s" cmd)
   (lambda (_)
     (when msg (message "%s" msg))
     (run-at-time 0.25 nil #'my/music-refresh))))

(defun my/music-play-pause ()
  "Toggle Play/Pause in Apple Music."
  (interactive)
  (my/music--control "playpause" "Apple Music: Play/Pause"))

(defun my/music-next ()
  "Skip to next track in Apple Music."
  (interactive)
  (my/music--control "next track" "Apple Music: Next track"))

(defun my/music-prev ()
  "Go to previous track in Apple Music."
  (interactive)
  (my/music--control "previous track" "Apple Music: Previous track"))

(defun my/music-seek-forward ()
  "Seek forward 10 seconds in Apple Music."
  (interactive)
  (my/music--control "set player position to (player position + 10)"))

(defun my/music-seek-backward ()
  "Seek backward 10 seconds in Apple Music."
  (interactive)
  (my/music--run-async
   "tell application \"Music\"
      set p to (player position) - 10
      if p < 0 then set p to 0
      set player position to p
    end tell"
   (lambda (_) (run-at-time 0.25 nil #'my/music-refresh))))

(defun my/music-vol-up ()
  "Increase Apple Music volume by 10%."
  (interactive)
  (my/music--control "set sound volume to (sound volume + 10)" "Apple Music: Volume +10%"))

(defun my/music-vol-down ()
  "Decrease Apple Music volume by 10%."
  (interactive)
  (my/music--control "set sound volume to (sound volume - 10)" "Apple Music: Volume -10%"))

(defun my/music-toggle-shuffle ()
  "Toggle Shuffle on/off in Apple Music."
  (interactive)
  (let ((next (not (plist-get my/music--state :shuffle))))
    (my/music--control
     (format "set shuffle enabled to %s" (if next "true" "false"))
     (format "Apple Music: Shuffle %s" (if next "ON" "OFF")))))

(defun my/music-cycle-repeat ()
  "Cycle Loop/Repeat mode in Apple Music: off -> all -> one -> off."
  (interactive)
  (let* ((cur (or (plist-get my/music--state :repeat) "off"))
         (next (cond ((string= cur "off") "all")
                     ((string= cur "all") "one")
                     (t "off"))))
    (my/music--control
     (format "set song repeat to %s" next)
     (format "Apple Music: Repeat %s" (upcase next)))))

(defun my/music-fetch-playlists (&optional callback force)
  "Fetch Apple Music user playlists asynchronously."
  (when (or force (not my/music--playlists-fetching))
    (setq my/music--playlists-fetching t)
    (my/music--run-async
     "tell application \"Music\"
        set plNames to name of user playlists
        set AppleScript's text item delimiters to linefeed
        return plNames as string
      end tell"
     (lambda (out)
       (setq my/music--playlists-fetching nil
             my/music--playlists (seq-remove #'string-empty-p (split-string out "\n" t)))
       (when callback (funcall callback my/music--playlists))
       (my/music--render-all)))))

(defun my/music-load-playlist-tracks (playlist)
  "Load ALL tracks for PLAYLIST quickly using bulk AppleScript property queries."
  (setq my/music--selected-playlist playlist
        my/music--playlist-tracks 'loading)
  (my/music--render-all)
  (my/music--run-async
   (format "tell application \"Music\"
              set pl to user playlist %S
              if (count of tracks of pl) is 0 then return \"\"
              set nList to name of tracks of pl
              set aList to artist of tracks of pl
              set idList to persistent ID of tracks of pl
              set AppleScript's text item delimiters to linefeed
              return (nList as string) & linefeed & \"===EMACS_SEP===\" & linefeed & (aList as string) & linefeed & \"===EMACS_SEP===\" & linefeed & (idList as string)
            end tell" playlist)
   (lambda (out)
     (if (string-empty-p out)
         (setq my/music--playlist-tracks nil)
       (pcase (split-string out "\n===EMACS_SEP===\n" nil)
         (`(,names-s ,artists-s ,ids-s)
          (let ((names (split-string names-s "\n"))
                (artists (split-string artists-s "\n"))
                (ids (split-string ids-s "\n")))
            (setq my/music--playlist-tracks
                  (cl-mapcar (lambda (n a id)
                               (cons (if (string-empty-p a) n (format "%s — %s" n a)) id))
                             names artists ids))))
         (_ (setq my/music--playlist-tracks nil))))
     (my/music--render-all))))

(defun my/music-play-playlist ()
  "Fuzzy-select and play a playlist from your Apple Music library."
  (interactive)
  (my/music-fetch-playlists
   (lambda (lists)
     (let ((choice (completing-read "Play Apple Music playlist: " lists nil t)))
       (my/music--control
        (format "play user playlist %S" choice)
        (format "Playing playlist: %s" choice))))
   t))

(defun my/music-search-and-play ()
  "Search your Apple Music library by track title/artist and play it."
  (interactive)
  (let ((query (read-string "Search Apple Music library: ")))
    (unless (string-empty-p query)
      (my/music--run-async
       (format "tell application \"Music\"
                  set hits to (search library playlist 1 for %S)
                  set outList to {}
                  set lim to count of hits
                  if lim > 50 then set lim to 50
                  repeat with i from 1 to lim
                    set trk to item i of hits
                    set end of outList to (name of trk & \" — \" & artist of trk & \"|||\" & (persistent ID of trk))
                  end repeat
                  set AppleScript's text item delimiters to linefeed
                  return outList as string
                end tell" query)
       (lambda (out)
         (let ((items (seq-remove #'string-empty-p (split-string out "\n" t))))
           (if (null items)
               (message "No tracks found matching %S" query)
             (let* ((pairs (mapcar (lambda (line)
                                     (let ((parts (split-string line "|||" nil)))
                                       (cons (car parts) (cadr parts))))
                                   items))
                    (choice (completing-read "Play track: " (mapcar #'car pairs) nil t))
                    (pid (cdr (assoc choice pairs))))
               (my/music--control
                (format "play (some track whose persistent ID is %S)" pid)
                (format "Playing: %s" choice))))))))))

;;; ============================================================================
;;; Pinned Top Player Pane + Independent Scrollable Lyrics/Playlists Pane
;;; ============================================================================

(defun my/music--insert-button (label action &optional face help)
  "Insert clickable button LABEL invoking ACTION, preserving Catppuccin & icon faces."
  (let* ((beg (point))
         (f (or face `(:foreground ,(my/music--color 'subtext1 "#bac2de"))))
         (map (make-sparse-keymap)))
    (define-key map [mouse-1] (lambda () (interactive) (funcall action)))
    (define-key map (kbd "RET") (lambda () (interactive) (funcall action)))
    (insert label)
    ;; Append base face so icon :family/:height/:foreground stay intact while
    ;; plain text gets full Catppuccin styling (bypassing default `button' face).
    (add-face-text-property beg (point) f t)
    (add-text-properties beg (point)
                         `(keymap ,map
                           mouse-face (:foreground ,(my/music--color 'mauve "#cba6f7") :weight bold)
                           pointer hand
                           help-echo ,help))))

(defun my/music--render-player ()
  "Render the pinned top `*Apple Music*' controls & progress bar pane."
  (when-let* ((buf (get-buffer my/music-player-buffer)))
    (with-current-buffer buf
      (let* ((inhibit-read-only t)
             (win (get-buffer-window buf))
             (st my/music--state)
             (width (max 18 (min 42 (- (if win (window-body-width win) 60) 20)))))
        (erase-buffer)
        (insert "\n")
        (if (not st)
            (progn
              (insert "  "
                      (propertize "Apple Music is not playing."
                                  'face `(:foreground ,(my/music--color 'overlay1 "#7f849c") :height 1.1))
                      "\n")
              (when my/music--last-error
                (insert "  "
                        (propertize (format "Note: %s" my/music--last-error)
                                    'face `(:foreground ,(my/music--color 'yellow "#f9e2af") :height 0.9))
                        "\n"))
              (insert "\n"))
          (let* ((playing (string= (plist-get st :state) "playing"))
                 (title (plist-get st :title))
                 (artist (plist-get st :artist))
                 (album (plist-get st :album))
                 (pos (plist-get st :pos))
                 (dur (plist-get st :dur))
                 (shuffle (plist-get st :shuffle))
                 (repeat (or (plist-get st :repeat) "off")))
            (insert "  "
                    (propertize (format "%s %s" (if playing "♫" "❚❚") title)
                                'face `(:foreground ,(my/music--color 'mauve "#cba6f7")
                                        :weight bold :height 1.2))
                    "\n  "
                    (propertize (if (string-empty-p album)
                                    artist
                                  (format "%s  •  %s" artist album))
                                'face `(:foreground ,(my/music--color 'subtext0 "#a6adc8")))
                    "\n\n  "
                    (propertize (my/music--fmt-time pos)
                                'face `(:foreground ,(my/music--color 'subtext1 "#bac2de")))
                    " "
                    (my/music--progress-bar pos dur width)
                    " "
                    (propertize (my/music--fmt-time dur)
                                'face `(:foreground ,(my/music--color 'overlay1 "#7f849c")))
                    "\n\n  ")
            (let ((btn-face `(:foreground ,(my/music--color 'subtext1 "#bac2de")))
                  (play-face `(:foreground ,(my/music--color 'peach "#fab387") :weight bold))
                  (shuf-face (if shuffle
                                 `(:foreground ,(my/music--color 'green "#a6e3a1") :weight bold)
                               `(:foreground ,(my/music--color 'overlay0 "#6c7086"))))
                  (rep-face (cond
                             ((string= repeat "one") `(:foreground ,(my/music--color 'peach "#fab387") :weight bold))
                             ((string= repeat "all") `(:foreground ,(my/music--color 'green "#a6e3a1") :weight bold))
                             (t `(:foreground ,(my/music--color 'overlay0 "#6c7086")))))
                  (rep-icon (if (string= repeat "one") "nf-md-repeat_once" "nf-md-repeat")))
              (my/music--insert-button (my/music--icon "nf-md-shuffle_variant" "S" 1.25 shuf-face)
                                       #'my/music-toggle-shuffle shuf-face
                                       (format "Shuffle: %s (z)" (if shuffle "ON" "OFF")))
              (insert "    ")
              (my/music--insert-button (my/music--icon "nf-md-skip_previous" "<<" 1.35 btn-face)
                                       #'my/music-prev btn-face "Previous track (p)")
              (insert "    ")
              (my/music--insert-button (my/music--icon "nf-md-rewind_10" "-10" 1.35 btn-face)
                                       #'my/music-seek-backward btn-face "Back 10s (←)")
              (insert "    ")
              (my/music--insert-button
               (if playing
                   (my/music--icon "nf-md-pause" "||" 1.45 play-face)
                 (my/music--icon "nf-md-play" ">" 1.45 play-face))
               #'my/music-play-pause play-face "Play / Pause (SPC)")
              (insert "    ")
              (my/music--insert-button (my/music--icon "nf-md-fast_forward_10" "+10" 1.35 btn-face)
                                       #'my/music-seek-forward btn-face "Forward 10s (→)")
              (insert "    ")
              (my/music--insert-button (my/music--icon "nf-md-skip_next" ">>" 1.35 btn-face)
                                       #'my/music-next btn-face "Next track (n)")
              (insert "    ")
              (my/music--insert-button (my/music--icon rep-icon "R" 1.25 rep-face)
                                       #'my/music-cycle-repeat rep-face
                                       (format "Repeat: %s (r)" (upcase repeat))))
            (insert "\n\n")))
        ;; Tabs + Follow toggle right inside the pinned player bar.
        (insert "  ")
        (let* ((key (and st (cons (plist-get st :title) (plist-get st :artist))))
               (cached (and key (gethash key my/music--lyrics-cache)))
               (cands (and cached (plist-get cached :candidates)))
               (idx (and cached (plist-get cached :index))))
          (my/music--insert-button
           " Lyrics "
           (lambda () (setq my/music--view 'lyrics) (my/music--render-all))
           (if (eq my/music--view 'lyrics)
               `(:background ,(my/music--color 'surface0 "#313244")
                 :foreground ,(my/music--color 'blue "#89b4fa") :weight bold)
             `(:foreground ,(my/music--color 'overlay1 "#7f849c"))))
          (when (and (eq my/music--view 'lyrics) (> (length cands) 1))
            (insert " ")
            (my/music--insert-button
             (format "(%d/%d)" (1+ (or idx 0)) (length cands))
             #'my/music-cycle-lyrics
             `(:foreground ,(my/music--color 'overlay1 "#7f849c") :height 0.9)
             "Switch lyric version (c)")))
        (insert "  ")
        (my/music--insert-button
         " Playlists "
         (lambda ()
           (setq my/music--view 'playlists)
           (unless my/music--playlists (my/music-fetch-playlists))
           (my/music--render-all))
         (if (eq my/music--view 'playlists)
             `(:background ,(my/music--color 'surface0 "#313244")
               :foreground ,(my/music--color 'blue "#89b4fa") :weight bold)
           `(:foreground ,(my/music--color 'overlay1 "#7f849c"))))
        (insert "  ")
        (my/music--insert-button
         " Search "
         #'my/music-search-and-play
         `(:foreground ,(my/music--color 'overlay1 "#7f849c")))
        (when (eq my/music--view 'lyrics)
          (insert "   ")
          (my/music--insert-button
           (if my/music--follow " Follow: ON " " Follow: OFF ")
           #'my/music-toggle-follow
           (if my/music--follow
               `(:foreground ,(my/music--color 'green "#a6e3a1"))
             `(:foreground ,(my/music--color 'overlay0 "#6c7086")))
           "Keep highlighted lyric pinned in place (a). Manual scrolling pauses it automatically."))
        (insert "\n  "
                (propertize (make-string (max 30 (- (if win (window-body-width win) 60) 4)) ?─)
                            'face `(:foreground ,(my/music--color 'surface0 "#313244")))
                "\n")
        (goto-char (point-min))))))

(defun my/music--render-lyrics-content (title artist pos)
  "Render full lyrics with top/bottom padding so the active line can stay pinned at row 5.
Returns buffer position of the active lyric line (or nil)."
  (let* ((key (cons title artist))
         (cached (gethash key my/music--lyrics-cache))
         (cands (and cached (plist-get cached :candidates)))
         (idx (and cached (plist-get cached :index)))
         (entry (and cands (nth (or idx 0) cands)))
         (active-pos nil))
    (cond
     ((not cached)
      (my/music--fetch-lyrics title artist)
      (insert "\n  " (propertize "Fetching lyrics from LRCLIB…\n"
                                 'face `(:foreground ,(my/music--color 'overlay0 "#6c7086") :slant italic))))
     ((not entry)
      (insert "\n  " (propertize "No lyrics found for this track on LRCLIB.\n"
                                 'face `(:foreground ,(my/music--color 'overlay0 "#6c7086") :slant italic))))
     ((eq (plist-get entry :type) 'plain)
      (insert "\n")
      (dolist (line (split-string (plist-get entry :data) "\n"))
        (insert "  " (propertize line 'face `(:foreground ,(my/music--color 'subtext1 "#bac2de"))) "\n"))
      (insert "\n"))
     ((eq (plist-get entry :type) 'synced)
      (let ((lines (plist-get entry :data))
            (cur-idx -1)
            (i 0))
        (dolist (pair lines)
          (when (<= (car pair) (or pos 0))
            (setq cur-idx i))
          (setq i (1+ i)))
        ;; Top padding allows even line 0 to sit pinned at `my/music-lock-row'.
        (insert (make-string my/music-lock-row ?\n))
        (cl-loop for line-idx from 0 below (length lines)
                 for (_ts . text) = (nth line-idx lines)
                 do (cond
                     ((= line-idx cur-idx)
                      (setq active-pos (point))
                      (insert "  "
                              (propertize text 'face `(:foreground ,(my/music--color 'peach "#fab387")
                                                       :weight bold :height 1.15))
                              "\n"))
                     ((< line-idx cur-idx)
                      (insert "  "
                              (propertize text 'face `(:foreground ,(my/music--color 'overlay0 "#6c7086")))
                              "\n"))
                     (t
                      (insert "  "
                              (propertize text 'face `(:foreground ,(my/music--color 'subtext0 "#a6adc8")))
                              "\n"))))
        ;; Bottom padding allows the very last lines to stay pinned at `my/music-lock-row' too.
        (insert (make-string 18 ?\n)))))
    active-pos))

(defun my/music--render-playlists-content ()
  "Insert interactive playlists or selected playlist tracks."
  (insert "\n")
  (cond
   (my/music--selected-playlist
    (insert "  ")
    (my/music--insert-button
     "← Back to playlists"
     (lambda ()
       (setq my/music--selected-playlist nil
             my/music--playlist-tracks nil)
       (my/music--render-all))
     `(:foreground ,(my/music--color 'blue "#89b4fa")))
    (insert "   ")
    (my/music--insert-button
     (concat (my/music--icon "nf-md-play" ">")
             " Play all \"" my/music--selected-playlist "\""
             (if (listp my/music--playlist-tracks)
                 (format " (%d tracks)" (length my/music--playlist-tracks))
               ""))
     (lambda ()
       (my/music--control (format "play user playlist %S" my/music--selected-playlist)
                          (format "Playing playlist: %s" my/music--selected-playlist)))
     `(:foreground ,(my/music--color 'green "#a6e3a1") :weight bold))
    (insert "\n\n")
    (cond
     ((eq my/music--playlist-tracks 'loading)
      (insert (propertize "  Loading tracks…\n"
                          'face `(:foreground ,(my/music--color 'overlay0 "#6c7086") :slant italic))))
     ((null my/music--playlist-tracks)
      (insert (propertize "  (Playlist is empty)\n"
                          'face `(:foreground ,(my/music--color 'overlay0 "#6c7086")))))
     (t
      (dolist (pair my/music--playlist-tracks)
        (let ((label (car pair))
              (pid (cdr pair)))
          (insert "  ")
          (my/music--insert-button
           (concat (my/music--icon "nf-md-music_note" "-") "  " label)
           (lambda ()
             (my/music--control (format "play (some track whose persistent ID is %S)" pid)
                                (format "Playing: %s" label)))
           `(:foreground ,(my/music--color 'text "#cdd6f4")))
          (insert "\n"))))))
   ((null my/music--playlists)
    (my/music-fetch-playlists)
    (insert (propertize "  Loading playlists from Apple Music…\n"
                        'face `(:foreground ,(my/music--color 'overlay0 "#6c7086") :slant italic))))
   (t
    (dolist (pl my/music--playlists)
      (let ((name pl))
        (insert "  ")
        (my/music--insert-button
         (concat (my/music--icon "nf-md-playlist_music" "*") "  " name)
         (lambda () (my/music-load-playlist-tracks name))
         `(:foreground ,(my/music--color 'blue "#89b4fa") :weight bold)
         "Open playlist tracks")
        (insert "   ")
        (my/music--insert-button
         (concat "[ " (my/music--icon "nf-md-play" ">") " ]")
         (lambda ()
           (my/music--control (format "play user playlist %S" name)
                              (format "Playing playlist: %s" name)))
         `(:foreground ,(my/music--color 'green "#a6e3a1"))
         "Play playlist immediately")
        (insert "\n")))))
  (insert "\n"))

(defun my/music--current-lyric-index (title artist pos)
  "Return the active lyric index for TITLE/ARTIST at POS, or nil."
  (when-let* ((cached (gethash (cons title artist) my/music--lyrics-cache))
              (cands (plist-get cached :candidates))
              (entry (nth (or (plist-get cached :index) 0) cands))
              (_ (eq (plist-get entry :type) 'synced)))
    (let ((cur -1) (i 0))
      (dolist (pair (plist-get entry :data))
        (when (<= (car pair) (or pos 0))
          (setq cur i))
        (setq i (1+ i)))
      cur)))

(defun my/music--render-content (&optional force)
  "Render the independent scrollable Lyrics / Playlists pane only when state changes."
  (when-let* ((buf (get-buffer my/music-content-buffer)))
    (let* ((st my/music--state)
           (title (and st (plist-get st :title)))
           (artist (and st (plist-get st :artist)))
           (pos (and st (plist-get st :pos)))
           (cached (and title (gethash (cons title artist) my/music--lyrics-cache)))
           (lidx (and title (my/music--current-lyric-index title artist pos)))
           (ckey (list my/music--view title artist
                       (and cached (plist-get cached :index))
                       (and cached (length (plist-get cached :candidates)))
                       lidx my/music--follow
                       my/music--playlists my/music--selected-playlist my/music--playlist-tracks)))
      (when (or force (not (equal ckey my/music--last-content-key)))
        (setq my/music--last-content-key ckey)
        (with-current-buffer buf
          (let* ((inhibit-read-only t)
                 (pt (point))
                 (win (get-buffer-window buf))
                 (wstart (and win (window-start win)))
                 (active-pos nil))
            (let ((my/music--programmatic-scroll t))
              (erase-buffer)
              (if (eq my/music--view 'playlists)
                  (my/music--render-playlists-content)
                (if st
                    (setq active-pos
                          (my/music--render-lyrics-content title artist pos))
                  (insert "\n  " (propertize "Start a track to see synced lyrics.\n"
                                             'face `(:foreground ,(my/music--color 'overlay0 "#6c7086") :slant italic)))))
              (cond
               ((and win (eq my/music--view 'lyrics) my/music--follow active-pos)
                (with-selected-window win
                  (goto-char active-pos)
                  (recenter my/music-lock-row)))
               (t
                (goto-char (min pt (point-max)))
                (when (and win wstart)
                  (set-window-start win (min wstart (point-max)))))))))))))

(defun my/music--ensure-content-pane ()
  "Ensure the bottom lyrics/playlists pane exists whenever `*Apple Music*' is visible."
  (when-let* ((pbuf (get-buffer my/music-player-buffer))
              (pwin (get-buffer-window pbuf)))
    (let ((cbuf (get-buffer-create my/music-content-buffer)))
      (unless (get-buffer-window cbuf)
        (with-current-buffer pbuf
          (setq-local mode-line-format nil
                      window-size-fixed nil))
        (with-current-buffer cbuf
          (unless (derived-mode-p 'my/apple-music-mode)
            (my/apple-music-mode))
          (add-hook 'window-scroll-functions #'my/music--on-user-scroll nil t))
        (when (> (window-total-height pwin) 15)
          (let ((bot-win (split-window pwin 13 'below)))
            (set-window-buffer bot-win cbuf)
            (set-window-dedicated-p pwin t)
            (set-window-prev-buffers bot-win nil)
            (with-current-buffer pbuf
              (setq-local window-size-fixed 'height))))))))

(defun my/music--render-all (&optional force)
  "Re-render the pinned player header and (when changed) the content pane."
  (my/music--ensure-content-pane)
  (my/music--render-player)
  (my/music--render-content force))

(defconst my/music--user-scroll-commands
  '(mwheel-scroll pixel-scroll-precision pixel-scroll-interpolate-up pixel-scroll-interpolate-down
    scroll-up-command scroll-down-command scroll-up scroll-down
    next-line previous-line beginning-of-buffer end-of-buffer)
  "Interactive commands considered intentional user scrolling in lyrics view.")

(defun my/music--on-user-scroll (_win _start)
  "Automatically pause lyric Follow ONLY on intentional user scroll commands."
  (when (and (not my/music--programmatic-scroll)
             (memq this-command my/music--user-scroll-commands)
             (eq my/music--view 'lyrics)
             my/music--follow)
    (setq my/music--follow nil)
    (my/music--render-player)))

(defun my/music-toggle-follow ()
  "Toggle locking the highlighted lyric line in place."
  (interactive)
  (setq my/music--follow (not my/music--follow))
  (my/music--render-all)
  (message "Lyrics follow: %s" (if my/music--follow "ON" "OFF")))

(defun my/music-toggle-view ()
  "Switch between Lyrics and Playlists in the content pane."
  (interactive)
  (setq my/music--view (if (eq my/music--view 'lyrics) 'playlists 'lyrics))
  (when (and (eq my/music--view 'playlists) (not my/music--playlists))
    (my/music-fetch-playlists))
  (my/music--render-all))

(defun my/music-close-player ()
  "Close both the pinned player pane and the lyrics/playlists pane cleanly."
  (interactive)
  (dolist (name (list my/music-content-buffer my/music-player-buffer))
    (when-let* ((buf (get-buffer name)))
      (when-let* ((win (get-buffer-window buf)))
        (when (not (one-window-p))
          (delete-window win)))
      (kill-buffer buf))))

(defvar-keymap my/apple-music-mode-map
  :parent special-mode-map
  "SPC"     #'my/music-play-pause
  "n"       #'my/music-next
  "p"       #'my/music-prev
  "<right>" #'my/music-seek-forward
  "<left>"  #'my/music-seek-backward
  "+"       #'my/music-vol-up
  "="       #'my/music-vol-up
  "-"       #'my/music-vol-down
  "TAB"     #'my/music-toggle-view
  "v"       #'my/music-toggle-view
  "a"       #'my/music-toggle-follow
  "c"       #'my/music-cycle-lyrics
  "z"       #'my/music-toggle-shuffle
  "r"       #'my/music-cycle-repeat
  "s"       #'my/music-search-and-play
  "l"       #'my/music-play-playlist
  "g"       #'my/music-refresh
  "q"       #'my/music-close-player
  "s-w"     #'my/music-close-player)

(define-derived-mode my/apple-music-mode special-mode "Apple Music"
  "Major mode for Apple Music player & independent lyrics/playlists panes."
  (visual-line-mode 1)
  (setq-local global-hl-line-mode nil
              line-spacing 0.2
              cursor-type nil
              word-wrap t
              word-wrap-by-category t
              wrap-prefix "  "
              fringe-indicator-alist '((continuation nil nil)))
  (hl-line-mode -1)
  (when (bound-and-true-p corfu-mode)
    (corfu-mode -1))
  (when (bound-and-true-p my/relative-line-numbers-mode)
    (my/relative-line-numbers-mode -1)))

;;;###autoload
(defun my/music-open-player ()
  "Open pinned `*Apple Music*' header above independent scrollable lyrics/playlists."
  (interactive)
  (let ((pbuf (get-buffer-create my/music-player-buffer))
        (cbuf (get-buffer-create my/music-content-buffer)))
    (with-current-buffer pbuf
      (unless (derived-mode-p 'my/apple-music-mode)
        (my/apple-music-mode))
      (setq-local mode-line-format nil
                  window-size-fixed 'height))
    (with-current-buffer cbuf
      (unless (derived-mode-p 'my/apple-music-mode)
        (my/apple-music-mode))
      (variable-pitch-mode 1)
      (add-hook 'window-scroll-functions #'my/music--on-user-scroll nil t))
    (if (and (get-buffer-window pbuf) (get-buffer-window cbuf))
        (select-window (get-buffer-window cbuf))
      (let ((created-split (one-window-p)))
        (when created-split
          (split-window-right)
          (other-window 1))
        (let* ((top-win (selected-window))
               (bot-win (split-window top-win 13 'below)))
          (set-window-buffer top-win pbuf)
          (set-window-buffer bot-win cbuf)
          (set-window-dedicated-p top-win t)
          (when created-split
            (set-window-prev-buffers top-win nil)
            (set-window-prev-buffers bot-win nil))
          (select-window bot-win))))
    (setq my/music--follow t)
    (my/music-refresh)
    (my/music--render-all)
    (my/music--schedule-tick)))

;; Start lightweight background polling when running interactively on macOS.
(when (and (eq system-type 'darwin) (not noninteractive))
  (add-hook 'emacs-startup-hook
            (lambda ()
              (my/music-refresh)
              (my/music--schedule-tick))))

(provide 'apple-music)
;;; apple-music.el ends here
