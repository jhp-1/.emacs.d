;;; joe-markdown-tables.el --- Window-width Markdown tables -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'markdown-mode)
(require 'subr-x)

(defvar-local joe/markdown-table-windows nil
  "Display state of Markdown tables in each window showing this buffer.")

(defconst joe/markdown-table-separator-regexp
  (rx line-start (* blank) (? "|" (* blank))
      (? ":") (+ "-") (? ":") (* blank)
      (* "|" (* blank) (? ":") (+ "-") (? ":") (* blank))
      (? "|") (* blank) line-end))

(defun joe/markdown-table-line-p ()
  "Return non-nil at the start of a possible table row."
  (and (looking-at-p ".*|")
       (not (markdown-code-block-at-point-p))
       (not (nth 4 (syntax-ppss)))))

(defun joe/markdown-table-wrap (cell width)
  "Wrap CELL to WIDTH columns, splitting long identifiers if necessary."
  (let (lines)
    (while (> (string-width cell) width)
      (let* ((prefix (truncate-string-to-width cell width))
             (end (max 1 (length prefix))))
        (unless (eq (aref cell end) ?\s)
          (cond
           ((string-match " +[^ ]*\\'" prefix)
            (setq end (match-beginning 0)))
           ((string-match "[-/][^/-]*\\'" prefix)
            (setq end (1+ (match-beginning 0))))))
        (push (substring cell 0 end) lines)
        (setq cell (string-trim-left (substring cell end) " +"))))
    (nreverse (cons cell lines))))

(defun joe/markdown-table-format-row (cells widths alignment indent)
  "Lay out CELLS with WIDTHS and ALIGNMENT below INDENT spaces."
  (let* ((wrapped (cl-mapcar #'joe/markdown-table-wrap cells widths))
         (height (apply #'max (mapcar #'length wrapped)))
         (prefix (concat (make-string indent ?\s) "| "))
         lines)
    (dotimes (_ height)
      (push (concat
             prefix
             (mapconcat
              #'identity
              (cl-mapcar
               (lambda (line width align)
                 (let* ((text (or line ""))
                        (padding (max 0 (- width (string-width text))))
                        (left (pcase align ('r padding) ('c (/ padding 2)) (_ 0))))
                   (concat (make-string left ?\s) text
                           (make-string (- padding left) ?\s))))
               (mapcar #'car wrapped) widths alignment)
              " | ")
             " |")
            lines)
      (setq wrapped (mapcar #'cdr wrapped)))
    (string-join (nreverse lines) "\n")))

(defun joe/markdown-table-rows (begin end)
  "Read the source positions and cells of the Markdown table at BEGIN to END."
  (font-lock-ensure begin end)
  (save-excursion
    (goto-char begin)
    (let (rows)
      (while (< (point) end)
        (let* ((start (point))
               (finish (line-end-position))
               ;; Keep font-lock's inline code faces while splitting at pipes.
               (text (markdown--remove-invisible-markup (buffer-substring start finish)))
               (cells (markdown--table-line-to-columns text)))
          (push (list start finish cells) rows))
        (forward-line 1))
      (nreverse rows))))

(defun joe/markdown-table-widths (rows columns budget)
  "Fit the COLUMNS of ROWS within BUDGET characters."
  (let ((widths (make-vector columns 2)))
    (dolist (row rows)
      (cl-loop for cell in (nth 2 row) for i from 0
               do (aset widths i (max (aref widths i)
                                      (min budget (string-width cell))))))
    (let ((excess (- (apply #'+ (append widths nil)) budget)))
      (dotimes (_ (max excess 0))
        (let ((i (cl-position (apply #'max (append widths nil)) widths)))
          (aset widths i (1- (aref widths i))))))
    (append widths nil)))

(defun joe/markdown-table-preview (window begin end width)
  "Display the table from BEGIN to END in WINDOW at WIDTH columns."
  (let* ((rows (joe/markdown-table-rows begin end))
         (header (nth 2 (car rows)))
         (rule (cadr rows))
         (separator (nth 2 rule))
         (indent (save-excursion
                   (goto-char begin)
                   (skip-chars-forward " \t")
                   (current-column))))
    (when (and header (= (length header) (length separator)))
      (let* ((data (cons (car rows) (cddr rows)))
             (columns (apply #'max (mapcar (lambda (row) (length (nth 2 row))) data)))
             (budget (- width indent 1 (* 3 columns)))
             (alignment (append (markdown-table-colfmt (string-join separator "|"))
                                (make-list (- columns (length separator)) 'd))))
        (when (>= budget (* 2 columns))
          (dolist (row data)
            (let ((cells (mapcar (lambda (cell)
                                   (string-trim (subst-char-in-string ?\t ?\s cell)))
                                 (nth 2 row))))
              (setf (nth 2 row) (append cells (make-list (- columns (length cells)) "")))))
          (let ((widths (joe/markdown-table-widths data columns budget)))
            (dolist (row rows)
              (let* ((line (if (eq row rule)
                               (concat (make-string indent ?\s) "|"
                                       (mapconcat (lambda (n) (make-string (+ n 2) ?-))
                                                  widths "|") "|")
                             (joe/markdown-table-format-row (nth 2 row) widths alignment indent)))
                     (overlay (make-overlay (car row) (cadr row))))
                (overlay-put overlay 'window window)
                (overlay-put overlay 'joe-markdown-table window)
                (overlay-put overlay 'evaporate t)
                (overlay-put overlay 'display
                             (propertize line 'face 'markdown-table-face))))))))))

(defun joe/markdown-table-redisplay (window)
  "Refresh Markdown table previews for WINDOW."
  (save-excursion
    (save-match-data
      (let* ((start (window-start window))
             (width (window-max-chars-per-line window 'markdown-table-face))
             (height (window-body-height window))
             (editing (when (eq window (selected-window))
                        (goto-char (window-point window))
                        (unless (bobp)
                          (beginning-of-line)
                          (and (joe/markdown-table-line-p) (point)))))
             (state (list (buffer-chars-modified-tick) (point-min) (point-max)
                          start width height editing)))
        (unless (equal state (gethash window joe/markdown-table-windows))
          (puthash window state joe/markdown-table-windows)
          (save-restriction
            (widen)
            (remove-overlays (point-min) (point-max) 'joe-markdown-table window)
            (maphash (lambda (cached _state)
                       (unless (and (window-live-p cached)
                                    (eq (window-buffer cached) (current-buffer)))
                         (remove-overlays (point-min) (point-max) 'joe-markdown-table cached)
                         (remhash cached joe/markdown-table-windows)))
                     joe/markdown-table-windows))
          (goto-char start)
          (beginning-of-line)
          (let ((limit (line-beginning-position (1+ height))))
            ;; Find the rule even when the window starts halfway down a table.
            (while (and (joe/markdown-table-line-p) (zerop (forward-line -1))))
            (while (re-search-forward joe/markdown-table-separator-regexp limit t)
              (beginning-of-line)
              (let ((rule (point)))
                (when (and (joe/markdown-table-line-p)
                           (zerop (forward-line -1))
                           (joe/markdown-table-line-p))
                  (let ((begin (point)))
                    (goto-char rule)
                    (forward-line 1)
                    (while (joe/markdown-table-line-p) (forward-line 1))
                    (unless (and editing (<= begin editing) (< editing (point)))
                      (joe/markdown-table-preview window begin (point) width))))
                (when (<= (point) rule)
                  (goto-char rule)
                  (forward-line 1))))))))))

(defun joe/markdown-table-clear ()
  "Remove Markdown table previews from this buffer."
  (when joe/markdown-table-windows
    (save-restriction
      (widen)
      (maphash (lambda (window _state)
                 (remove-overlays (point-min) (point-max) 'joe-markdown-table window))
               joe/markdown-table-windows))
    (setq joe/markdown-table-windows nil)))

(define-minor-mode joe/markdown-table-display-mode
  "Show Markdown tables with aligned columns and wrapped cells.
Move point into a table in the selected window to edit its source."
  :init-value nil
  (if joe/markdown-table-display-mode
      (progn
        (setq joe/markdown-table-windows (or joe/markdown-table-windows
                                             (make-hash-table :test #'eq :weakness 'key)))
        (add-hook 'pre-redisplay-functions #'joe/markdown-table-redisplay nil t)
        (add-hook 'change-major-mode-hook #'joe/markdown-table-clear nil t))
    (remove-hook 'pre-redisplay-functions #'joe/markdown-table-redisplay t)
    (remove-hook 'change-major-mode-hook #'joe/markdown-table-clear t)
    (joe/markdown-table-clear)))

(provide 'joe-markdown-tables)
;;; joe-markdown-tables.el ends here
