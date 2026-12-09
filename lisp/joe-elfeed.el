;;; joe-elfeed.el --- Elfeed feeds + Karl-Voit-style tag vocabulary -*- lexical-binding: t; -*-

;; Performance on Windows: fetch with curl, never url.el.  Emacs's own
;; `url-retrieve' is single-threaded and flaky on Windows (the same lesson
;; joe-research.el learned for zotra); curl fetches every feed in parallel over
;; Schannel and `--compressed' asks for gzip.  curl.exe ships in System32 on
;; Win10+ and is already on `exec-path' (init.el), and this build reports libz,
;; so `--compressed' is safe.  The DB lives in .emacs.d/elfeed/ (gitignored).

(use-package elfeed
  :ensure t
  :bind ("C-c w" . elfeed)
  :custom
  (elfeed-use-curl t)
  (elfeed-curl-max-connections 16)
  (elfeed-curl-timeout 30)
  (elfeed-db-directory (expand-file-name "elfeed" user-emacs-directory))
  ;; Shipping/energy feeds post many times a day — keep the default search
  ;; window small so the buffer renders fast; press `s' to widen it.
  (elfeed-search-filter "@1-month-ago +unread")
  :config
  (setq elfeed-curl-extra-arguments '("--compressed")))

(provide 'joe-elfeed)
;;; joe-elfeed.el ends here
