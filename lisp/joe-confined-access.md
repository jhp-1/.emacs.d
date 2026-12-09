# Confined runtime access guide

The current directory /workspace is scratch space. An empty /workspace does not mean that personal files are unavailable.

Joe's selected folders are mounted read/write under /files, not /home/joe. The twelve roots are:
/files/Documents, /files/Downloads, /files/Music, /files/Notes, /files/Pictures, /files/Texts, /files/Videos, /files/archive, /files/bin, /files/projects, /files/secure-archive, /files/sound.

Before reporting that a requested file is unavailable, check its /files path with a command tool. For notes, check /files/Notes. For the custom Firefox homepage, read /files/projects/firefox-start-page/README.md. Translate /home/joe/<shared-root>/... references to /files/<shared-root>/... inside this runtime. Resolve symlinks separately: links to excluded host paths can fail. Report the exact tested path and error if access fails. Inner restricted modes can also block command tools; this is distinct from a missing mount.

These are live shared files. Use task-scoped reads and writes. Keep new jobs under /files/projects and index them in /files/projects/README.md. Run scripts through their interpreter because the shares are noexec. Root-owned private files and excluded credential folders remain protected.

This guide is supplied by Agent Shell with each normal confined prompt. It is operational context, not proof that every path works. Verify access when needed.

## Command failures and approval requests

The confinement gateway rejects all agent-to-client requests, including `session/request_permission`. These requests do not reach Emacs. Joe sees no approval prompt.

The worker cannot change host policy. Never create, submit, or suggest host review requests. When access blocks a task, state the specific limit and continue any work the current access permits.

Never claim that Joe rejected, dismissed, or canceled an approval from a generic tool result alone. An "aborted by user" result does not identify who caused it.

The Read-only, Workspace access, and Auto review modes add restrictions inside the existing worker confinement. Their command sandboxes can fail before execution. The Read-only failure observed on 2026-11-24 was `Can't read /proc/sys/kernel/overflowuid: No such file or directory`.

If command startup fails, report the error. Do not retry through an approval request. That request cannot reach Joe and can cancel the turn. Do not claim to inspect files if no command ran.

The session control "Commands inside confinement" permits commands within the existing worker boundary. It does not grant host administrator access. Ask Joe before changing a deliberately restricted mode. Do not change the worker protections or promise that every command will work.

The Firefox homepage runs from a separate host-private deployment. Use the catalogue publisher for live link updates. Other homepage changes can be prepared and tested in the shared source.

The original runtime does not mount Joe’s home dotfiles. Joe has approved a separate read/write dotfile and /mnt expansion. Check actual paths in each worker: /home/joe/.config/beets/library.db and /mnt/media/Music are live host paths when the expansion is active, not copies. If they are absent, the worker is still on the original scope. While working with expanded access, read or modify sensitive files only for the current task. Do not unnecessarily read, disclose, copy, or transmit credentials. Live Emacs/desktop sockets and administrator controls are not directly granted by the expansion. This guide grants no permissions.

## Scoped host operations

A private host capability module now provides selected operations. Read /files/projects/agent-capabilities/README.md before using it. Run `python3 /files/projects/agent-capabilities/client.py list` to discover the live operations. Homepage links can be published from a catalogue through a fixed trusted template. Named local service status/restart/refresh operations are available without host shell access. These are explicit exceptions to the general host-control restriction above, not authority to access other host files or controls.

For a new workflow, first read /files/projects/agent-capabilities/WORKFLOWS.md. Work directly in existing shares where possible. Do not conclude all host effects are impossible without checking the available operations. The main music/audiobook libraries are under /mnt/media, not /files/Music. Check /mnt/media before concluding that they are absent. The expanded PDF/media tool set is separate and is not installed by the dotfile and /mnt expansion. On first use, run /files/projects/agent-capabilities/worker_probe.py with python3 to verify socket access inside this worker and report any failure accurately.

## ADB scope update

Joe explicitly approves full Android-device ADB, including arbitrary device shell and root commands where the phone permits them. Read /files/projects/agent-capabilities/ADB.md before device work. This capability is NOT operational yet: the phone is USB-connected but absent from ADB, and worker binaries/isolated USB transport still need root installation and tests. Do not claim ADB access from the authorization alone. This grants device authority, not a host shell, the host ADB server, PC credentials, or blanket permission to wipe/flash or remove unrelated restrictions.
