;;; joe-ai.el --- Coding agents in Emacs buffers -*- lexical-binding: t; -*-

;;; Commentary:
;; Codex (and any other ACP-speaking agent) in a native Emacs buffer,
;; via agent-shell.  Chosen over claude-code-ide.el and claude-code.el
;; specifically because of this machine: both of those drive the real CLI TUI
;; inside a terminal emulator, and every terminal backend they support is
;; either a native module we cannot build here (vterm — see the
;; `joe/nix-emacs-p' note in early-init.el) or the visibly glitchier `eat'.
;; agent-shell renders the conversation itself, so its whole dependency chain
;; — shell-maker, acp — is pure Elisp and installs from MELPA unchanged.
;;
;; The trade-off to remember: ACP is a layer behind the CLI, so newly shipped
;; Claude Code features (skills, hooks, new slash commands) can take a while to
;; surface here.  When something is missing, the CLI in a terminal is the
;; historical fallback. New Agent Shell host launches are now blocked.
;; Use the confined runtime instead. Explicit host CLI execution remains outside
;; this Emacs safeguard.

;;; Code:

;; Called from `:config', so it is genuinely defined by the time it runs — the
;; declaration only quiets the byte-compiler, which matters wherever
;; compile-angel is enabled.
;; (declare-function agent-shell-openai-make-authentication
;;                   "agent-shell-openai")
(declare-function agent-shell-anthropic-make-authentication "agent-shell-anthropic")
(declare-function agent-shell-make-environment-variables "agent-shell")

;;;; agent-shell

(with-eval-after-load 'embark
  (require 'joe-agent-shell-links))

(defun joe/agent-shell-parse-shared-link (parse url)
  "Resolve confined Agent Shell links to the matching desktop files."
  (or (funcall parse url)
      (unless (file-remote-p default-directory)
        (let ((case-fold-search nil))
          (when (string-match
                 (rx bos (? "file://") "/files/"
                     (group (or "Documents" "Downloads" "Music" "Notes"
                                "Pictures" "Texts" "Videos" "archive" "bin"
                                "projects" "secure-archive" "sound"))
                     "/" (group (* anything)) eos)
                 url)
            (let* ((share (match-string 1 url))
                   (target (match-string 2 url))
                   (root (expand-file-name (concat "~/" share "/")))
                   (link (funcall parse (concat root target))))
              (when-let* ((file (alist-get :file link))
                          ((file-in-directory-p file root)))
                link)))))))

(with-eval-after-load 'agent-shell-markdown
  (unless (advice-member-p #'joe/agent-shell-parse-shared-link
                           'agent-shell-markdown--parse-local-link)
    (advice-add 'agent-shell-markdown--parse-local-link :around
                #'joe/agent-shell-parse-shared-link)))
;; `pixel-scroll-precision-interpolate' forces repeated redisplay during a
;; wheel gesture.  In a long Agent Shell buffer that can wedge Emacs's main
;; thread inside native redisplay, so keep pixel scrolling but skip its
;; animation in these buffers.
(defun joe/agent-shell-disable-scroll-interpolation ()
  "Use direct pixel scrolling in Agent Shell buffers on PGTK."
  (when (and (bound-and-true-p joe/nix-emacs-p) (featurep 'pgtk))
    (setq-local pixel-scroll-precision-interpolate-mice nil
                pixel-scroll-precision-large-scroll-height nil)))

;; agent-shell talks to Claude through the ACP adapter, an npm package, NOT to
;; the `claude' binary directly.  Install it with:
;;
;;   npm install -g --prefix ~/.npm-global @agentclientprotocol/claude-agent-acp
;;
;; The `--prefix' is required: npm's default prefix is the nodejs derivation in
;; /nix/store, which is read-only.  (The package was called `claude-code-acp'
;; until mid-2026; anything still naming that is stale.)
;;
;; Two further notes for this host, both consequences of a noexec /home:
;;
;;   - npm's ~/.npm-global/bin/claude-agent-acp is a symlink to dist/index.js
;;     with a shebang.  Running it dies with EACCES, and `executable-find'
;;     never sees it, so agent-shell's default command cannot work.  Invoking
;;     `node' on the .js explicitly sidesteps this: node is in the store and
;;     executable, and it reads the script as data.
;;   - The adapter then spawns the real `claude' CLI, which lives in
;;     /run/current-system/sw/bin — in the store, so exec is fine there.
;;
;; Version skew between the Elisp and the adapter is the likeliest breakage:
;; auto-package-update moves agent-shell/acp/shell-maker on its 7-day timer and
;; knows nothing about npm.  If a session stops handshaking, re-run the npm
;; command above before debugging anything else.
(defvar joe/claude-acp-program
  (expand-file-name
   "lib/node_modules/@agentclientprotocol/claude-agent-acp/dist/index.js"
   "~/.npm-global")
  "Path to the ACP adapter's entry script.")

(use-package agent-shell
  :ensure t
  :defer t
  ;; Agent Shell 1.0 names shell buffers after the session title and follows
  ;; title updates natively, so no custom title-tracking hook is needed.
  :hook ((agent-shell-mode . olivetti-mode)
         (agent-shell-mode . joe/agent-shell-disable-scroll-interpolation))
  ;; `:config', not `:init'.  All three settings live in agent-shell-anthropic,
  ;; which agent-shell.el requires — so in `:init' the constructor below is a
  ;; void function and startup dies with a use-package error.  Nothing reads
  ;; these before the package loads, so deferring them costs nothing.
  :config
  (setq agent-shell-header-style 'text
        ;; Keep the shell buffer as the default interaction mode; the viewport
        ;; remains available on demand.  Show token usage after each turn.
        ;; Both are optional agent-shell features; the confined connectors
        ;; still enforce their own fixed launch rules.
        agent-shell-prefer-viewport-interaction nil
        agent-shell-show-usage-at-turn-end t)
  ;; Reuse the subscription login the `claude' CLI already holds, rather than
  ;; putting an API key in a file that lives in a public git repo.  Refresh it
  ;; with `claude setup-token' if sessions start failing to authenticate.
  (setq agent-shell-anthropic-authentication
        (agent-shell-anthropic-make-authentication :login t))
  ;; (setq agent-shell-openai-authentication
  ;;     (agent-shell-openai-make-authentication :login t))
  ;; Codex comes from Nix on this machine. Keep agent-shell on the store-backed
  ;; ACP binary and give Codex a real terminal environment; Emacs otherwise
  ;; launches it with TERM=dumb and stale TERMINFO_DIRS entries.
  ;; (setq agent-shell-openai-codex-acp-command
  ;;       (list (or (executable-find "codex-acp") "codex-acp")))
  ;; (setq agent-shell-openai-codex-environment
  ;;       (append
  ;;        (agent-shell-make-environment-variables
  ;;         "TERM" "xterm-256color"
  ;;         "TERMINFO_DIRS" "/run/current-system/sw/share/terminfo")
  ;;        '("NO_COLOR")))
  ;; The confined default is installed below, after its definition is loaded.
  ;; These provider defaults do not change the outer confinement policy.
  (setq agent-shell-openai-default-model-id "gpt-6.2-sol"
        agent-shell-openai-default-session-mode-id "agent-full-access")
  (when (bound-and-true-p joe/noexec-home-p)
    (setq agent-shell-anthropic-claude-acp-command
          (list "node" joe/claude-acp-program))
    ;; Second, separate noexec casualty. The adapter does not drive the `claude'
    ;; on PATH: it bundles its own copy of the CLI, as a platform binary under
    ;; node_modules/@anthropic-ai/claude-agent-sdk-linux-x64/claude, and spawns
    ;; that. Which lands in /home, so it cannot be exec'd here — `session/new'
    ;; fails with "exists but failed to launch". The adapter's own diagnostic
    ;; blames a musl/glibc mismatch; that is a plausible guess in general and
    ;; the wrong one here, so do not go chasing loaders.
    ;;
    ;; CLAUDE_CODE_EXECUTABLE takes precedence over the bundled binary, so point
    ;; it at the Nix one — in the store, so executable, and the version we
    ;; actually keep updated. Resolved via `executable-find' rather than
    ;; hardcoded, since the store path changes on every rebuild.
    (when-let* ((claude (executable-find "claude")))
      (setq agent-shell-anthropic-claude-environment
            (agent-shell-make-environment-variables
             "CLAUDE_CODE_EXECUTABLE" claude))))
  :bind
  ;; `C-c a' is org-agenda and `C-c s' is eshell; `C-c z' is the
  ;; nearest free key, and matches the C-c z-as-REPL-toggle convention.
  ;; Its uppercase companion switches among existing agent sessions.
  (("C-c z" . joe/confined-agent)
   ("C-c Z" . agent-shell-switch-buffer)))

(defun joe/agent-shell-notifications--shell-in-front-p (shell-buffer)
  "Return non-nil when SHELL-BUFFER is what the selected Emacs window shows.
A focused frame displaying a different buffer counts as being away from the
shell, even when the shell is visible in another window.  An unfocused or
unknown frame also counts as away, so notifications fire promptly then."
  (when (eq t (frame-focus-state (selected-frame)))
    (let ((selected (window-buffer (selected-window)))
          (viewport (agent-shell-viewport--buffer
                     :shell-buffer shell-buffer
                     :existing-only t)))
      (or (eq selected shell-buffer)
          (and viewport (eq selected viewport))))))

(defun joe/agent-shell-notifications--context ()
  "Return a short description of the current shell for notifications."
  (let* ((state (and (bound-and-true-p agent-shell--state) agent-shell--state))
         (agent (or (map-nested-elt state '(:agent-config :buffer-name))
                    "Agent"))
         (title (or (and (fboundp 'agent-shell-session-title)
                         (agent-shell-session-title))
                    (buffer-name)))
         (cwd (and (fboundp 'agent-shell-cwd)
                   (ignore-errors (agent-shell-cwd))))
         (project (and cwd
                       (abbreviate-file-name (directory-file-name cwd)))))
    (list :agent agent
          :title (string-trim (replace-regexp-in-string "\n.*" "" title))
          :project project)))

(defun joe/agent-shell-notifications--format (type event)
  "Build descriptive notification content for TYPE and EVENT."
  (let* ((ctx (joe/agent-shell-notifications--context))
         (agent (plist-get ctx :agent))
         (session (plist-get ctx :title))
         (project (plist-get ctx :project))
         (where (string-join
                 (delq nil (list session (and project (concat "in " project))))
                 " · ")))
    (pcase type
      ('permission-request
       (let* ((tool-call (map-nested-elt event '(:data :tool-call)))
              (kind (map-elt tool-call :kind))
              (detail (agent-shell-notifications--format-permission-message
                       tool-call))
              (action (if (and kind (not (string-empty-p kind)))
                          (capitalize kind)
                        "Permission")))
         (list :title (format "%s needs permission: %s" agent action)
               :body (string-join
                      (delq nil (list detail where))
                      "\n"))))
      ('turn-complete
       (list :title (if (equal (map-nested-elt event '(:data :stop-reason))
                               "end_turn")
                        (format "%s finished" agent)
                      (format "%s stopped" agent))
             :body (or (and (not (string-empty-p where)) where)
                       session)))
      (_ (list :title (format "%s: %s" agent type))))))

(when-let* ((runtime (bound-and-true-p joe/host-runtime-directory)))
  (add-to-list 'load-path (expand-file-name "agent-shell-notifications" runtime))
  (use-package agent-shell-notifications
    ;; Load the fixed host copy, not the agent-writable source checkout.
    :ensure nil
    :after agent-shell
    :hook (agent-shell-mode . agent-shell-notifications-mode)
    :config
    ;; Notify only when the shell is not the selected buffer in a focused
    ;; frame: another buffer (even in a split with the shell visible) or a
    ;; different application.  No idle reminder while sitting in the shell.
    (setq agent-shell-notifications-shell-visible-function
          #'joe/agent-shell-notifications--shell-in-front-p
          agent-shell-notifications-idle-notifications nil
          agent-shell-notifications-timeout 8
          agent-shell-notifications-format-function
          #'joe/agent-shell-notifications--format)))

(defun joe/agent-recall-style-transcript ()
  "Give an Agent Recall transcript a read-only reading layout."
  (when agent-recall-transcript-mode
    (visual-line-mode 1)
    (olivetti-mode 1)
    (when (derived-mode-p 'markdown-mode)
      ;; Hide source punctuation without changing the transcript file.
      (setq-local markdown-fontify-code-blocks-natively t)
      (markdown-toggle-markup-hiding 1))))

(when-let* ((runtime (bound-and-true-p joe/host-runtime-directory)))
  (add-to-list 'load-path (expand-file-name "agent-recall" runtime))
  (use-package agent-recall
    ;; Source updates require review before replacing this fixed host copy.
    :ensure nil
    :after agent-shell
    :hook ((agent-shell-mode . agent-recall-track-sessions)
           (agent-recall-transcript-mode . joe/agent-recall-style-transcript))
    :config
    (setq agent-recall-search-paths '("~/projects" "~/.emacs.d" "~/Notes" "~/Downloads")
          agent-recall-extra-transcript-dirs '((:dir "~/.agent-shell/transcripts"))
          agent-recall-search-function 'consult-ripgrep
          agent-recall-browse-sort 'modified-desc)))

;; New default sessions use the confined service. No unrestricted fallback.
;; Existing conversations are not migrated or killed.
(require 'joe-confined-agent)
(joe/confined-agent-use-as-default)

(provide 'joe-ai)
;;; joe-ai.el ends here
