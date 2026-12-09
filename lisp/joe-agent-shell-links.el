;;; joe-agent-shell-links.el --- Embark actions for rendered links -*- lexical-binding: t; -*-

(require 'agent-shell-markdown)
(require 'embark)

(defun joe/agent-shell-open-link (target)
  "Open link TARGET, preserving file line and column references."
  (interactive "sOpen link: ")
  (agent-shell-markdown--open-link target))

(defun joe/agent-shell-copy-link (target)
  "Copy link TARGET, rather than its displayed label."
  (interactive "sCopy link: ")
  (kill-new target)
  (message "Copied link: %s" target))

(defvar joe/agent-shell-link-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map embark-general-map)
    (define-key map (kbd "RET") #'joe/agent-shell-open-link)
    (define-key map (kbd "o") #'joe/agent-shell-open-link)
    (define-key map (kbd "w") #'joe/agent-shell-copy-link)
    (define-key map (kbd "c") #'joe/agent-shell-copy-link)
    map)
  "Open and copy actions for rendered Agent Shell links.")

(defun joe/embark-agent-shell-link ()
  "Return the rendered link target and label bounds at point."
  (when (and (derived-mode-p 'agent-shell-mode) (not (use-region-p)))
    (when-let* ((url (agent-shell-markdown-link-url-at-point)))
      `(joe-agent-shell-link ,url
        ,(or (previous-single-property-change
              (min (1+ (point)) (point-max)) 'agent-shell-markdown-url)
             (point-min))
        . ,(or (next-single-property-change
                (point) 'agent-shell-markdown-url)
               (point-max))))))

(defun joe/agent-shell-enable-link-actions ()
  "Prefer rendered link destinations in this Agent Shell buffer."
  (add-hook 'embark-target-finders #'joe/embark-agent-shell-link nil t))

(add-to-list 'embark-keymap-alist
             '(joe-agent-shell-link . joe/agent-shell-link-map))
(add-to-list 'embark-default-action-overrides
             '(joe-agent-shell-link . joe/agent-shell-open-link))
(add-hook 'agent-shell-mode-hook #'joe/agent-shell-enable-link-actions)

(provide 'joe-agent-shell-links)
;;; joe-agent-shell-links.el ends here
