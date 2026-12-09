;;; joe-confined-agent.el --- Confined Agent Shell launcher -*- lexical-binding: t; -*-
(require 'agent-shell)
(defun joe/confined-agent-config ()
  "Return the fixed confined-runtime config. No host auth or MCP tools."
  (agent-shell-make-agent-config
   :identifier 'confined-codex
   :mode-line-name "Codex"
   :buffer-name "Codex"
   :shell-prompt "Codex> "
   :shell-prompt-regexp "Codex> "
   :welcome-function (lambda (_config)
                       "Confined Codex: your selected data folders are read/write under /files/. Model, effort and mode controls stay inside confinement; no live Emacs or administrator control.")
   :needs-authentication nil
   :mcp-servers []
   :client-maker (lambda (buffer)
                   (with-current-buffer buffer
                     (setq-local agent-shell-text-file-capabilities nil))
                   (agent-shell--make-acp-client
                    :command "/run/current-system/sw/bin/agent-confined-codex"
                    :context-buffer buffer))))
(defun joe/confined-agent ()
  "Start the confined agent with explicit /files/ shares. Keep existing conversations."
  (interactive)
  (let ((agent-shell-text-file-capabilities nil))
    (agent-shell--dwim :config (joe/confined-agent-config) :new-shell t)))
(defun joe/confined-agent--use-codex-name ()
  "Set the display name of the confined shell in the current buffer."
  (when-let* ((config (map-elt agent-shell--state :agent-config))
              ((eq (map-elt config :identifier) 'confined-codex)))
    (setcdr (assq :buffer-name config) "Codex")
    (setcdr (assq :mode-line-name config) "Codex")
    (when (equal mode-name "Confined Codex")
      (setq mode-name "Codex"))
    (let* ((name (buffer-name))
           (prefix (agent-shell--buffer-name-prefix "Codex"))
           (target
            (cond
             ((string-prefix-p "Confined Codex:" name)
              (string-remove-prefix "Confined " name))
             ((or (and prefix (string-prefix-p prefix name))
                  (string-prefix-p "Confined Codex" name))
              "Codex"))))
      (when target
        (shell-maker-set-buffer-name (current-buffer) target)))))

(add-hook 'agent-shell-mode-hook #'joe/confined-agent--use-codex-name)

(defun joe/confined-agent-use-as-default ()
  "Use confinement for new default sessions. Preserve existing conversations."
  ;; Keep the ordinary agent picker on the confined factory. This is UX,
  ;; not an OS boundary: explicit host launch commands still exist.
  (setq agent-shell-agent-configs (list #'joe/confined-agent-config)
        agent-shell-preferred-agent-config (joe/confined-agent-config))
  (global-set-key (kbd "C-c z") #'joe/confined-agent))

;; These checks prevent accidental host launches through Agent Shell. They are
;; not an OS boundary against arbitrary Elisp or an unrestricted host process.
(defun joe/confined-agent--guard-client (original &rest arguments)
  "Allow only the fixed connector, without launch overrides."
  (unless (and (equal (plist-get arguments :command)
                      "/run/current-system/sw/bin/agent-confined-codex")
               (null (plist-get arguments :command-params))
               (null (plist-get arguments :environment-variables))
               (null agent-shell-command-prefix))
    (user-error "Host agent launch blocked. Use C-c z for confined Codex"))
  (apply original arguments))

(defun joe/confined-agent--guard-start (original &rest arguments)
  "Reject old provider configurations before creating a shell."
  (unless (eq (map-elt (plist-get arguments :config) :identifier)
              'confined-codex)
    (user-error "Unconfined agent configuration blocked. Use C-c z"))
  (apply original arguments))

(defun joe/confined-agent--guard-restart (original &rest arguments)
  "Reject host-agent restart before it destroys an existing conversation."
  (when-let* ((buffer (agent-shell--current-shell)))
    (unless (eq (map-nested-elt (buffer-local-value 'agent-shell--state buffer)
                               '(:agent-config :identifier))
                'confined-codex)
      (user-error "Host-agent restart blocked. Conversation preserved. Use C-c z")))
  (apply original arguments))

(dolist (pair '((agent-shell--make-acp-client . joe/confined-agent--guard-client)
                (agent-shell--start . joe/confined-agent--guard-start)
                (agent-shell-restart . joe/confined-agent--guard-restart)))
  (unless (advice-member-p (cdr pair) (car pair))
    (advice-add (car pair) :around (cdr pair))))

;; Never run file/directory-local eval, including previously whitelisted forms.
(setq-default enable-local-eval nil)

(defun joe/confined-agent--add-access-memory (blocks)
  "Include the fixed access guide in confined text prompts only."
  (if (not (eq (map-nested-elt agent-shell--state '(:agent-config :identifier))
               'confined-codex))
      blocks
    (let ((guide (with-temp-buffer
                   (set-buffer-multibyte nil)
                   (insert-file-contents-literally
                    (expand-file-name "lisp/joe-confined-access.md" user-emacs-directory))
                   ;; ACP's JSON serializer needs Unicode text, not raw UTF-8 bytes.
                   (decode-coding-string (buffer-string) 'utf-8-unix)))
          (result (copy-tree blocks t)))
      ;; Keep the block count and types unchanged for the text-only gate.
      ;; Failure to load the guide stops submission instead of hiding the error.
      (unless (and (> (length result) 0)
                   (equal (map-elt (elt result 0) 'type) "text"))
        (user-error "Confined prompt requires a text block for the access guide"))
      (setf (alist-get 'text (elt result 0))
            (concat "<confined-access-context>\n" guide
                    "</confined-access-context>\n\n"
                    (map-elt (elt result 0) 'text)))
      result)))

(unless (advice-member-p #'joe/confined-agent--add-access-memory
                         'agent-shell--prompt-content-blocks)
  (advice-add 'agent-shell--prompt-content-blocks :filter-return
              #'joe/confined-agent--add-access-memory))

(provide 'joe-confined-agent)
