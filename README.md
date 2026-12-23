# Orbis

![Orbis](assets/monogram.png)

[Português (Brasil)](README.pt-BR.md)

**Your workspace, on your own device.**

Orbis brings notes, tasks, calendars, projects, files, conversations and visual references together in a modular workspace. Each installation has its own identity and storage. Use it on your own, connect devices over your local network when you choose, or collaborate in teams with project-specific permissions. No mandatory cloud account or AI provider.

**[Download Windows 2.0.6](https://github.com/erikemiranda/orbis/releases/download/v2.0.6/Orbis-Setup.exe)** · **[Download Android 1.1.15](https://github.com/erikemiranda/orbis/releases/download/v1.1.15/Orbis-1.1.15.apk)** · [Release history](https://github.com/erikemiranda/orbis/releases)

**[Illustrated User Manual (English PDF · 33 pages)](https://github.com/erikemiranda/orbis/releases/download/v2.0.1/Orbis-User-Manual-EN-2.0.1-1.1.13.pdf)**

## See Orbis in action

These clips show actual Orbis interfaces with a fictional creative project. The default is **Light / Amber with IBM Plex Sans**. The five desktop demonstrations use the native desktop implementation for Windows 2.0.6, recorded in a Linux test environment. The portrait demonstrations use the Android 1.1.15 connected and local interfaces in a responsive test environment. The pairing and shared conversation clips show the connected interfaces; the simulated camera sequence is explicitly labeled and is not a physical Android camera test.

### Modular workspace

Drag tools into up to four independently resizable panels, then save and restore named workspace layouts.

![Modular workspace and screen profiles](docs/demos/en/01_modular-workspace.gif)

### Connected ideas and planning

Write Markdown notes with optional autosave; connect related ideas and explore the note graph.

![Notes and knowledge graph](docs/demos/en/02_notes-and-graph.gif)

Plan tasks across Kanban, calendar and timeline views without switching applications.

![Kanban, calendar and timeline](docs/demos/en/03_kanban-calendar-timeline.gif)

Arrange images and text on a freeform reference board.

![Visual reference board](docs/demos/en/04_reference-board.gif)

### Make it yours

Choose from 30+ ready-made appearances (32 web combinations based on four theme families and eight accents; 30 curated Windows themes), custom accents, fonts and interface scales. The default is Light / Amber with IBM Plex Sans. JetBrains Mono and system fonts are also available. Set separate day and night appearances, schedule both switch times, and enable automatic switching when you want it. English is the default language; choose Portuguese (Brazil), French or Spanish in Settings.

![Themes and personalization](docs/demos/en/05_themes-customization.gif)

### Orbis on Android

The responsive interface adapts to portrait and landscape orientations, with touch-friendly menus and integrated media and file viewers.

<p align="center">
  <img src="docs/demos/en/06_android-tasks.gif" alt="Create a task and view the calendar" width="315">
  <img src="docs/demos/en/07_android-chat-pdf.gif" alt="Chat audio and PDF reading" width="315">
</p>
<p align="center">
  <img src="docs/demos/en/08_android-files-video.gif" alt="File thumbnails, image zoom and video" width="315">
  <img src="docs/demos/en/09_android-personal-mode.gif" alt="Personal mode and optional connection" width="315">
</p>

### Optional phone pairing and shared conversations

A desktop host can generate a QR code for pairing an Android phone on the same private network. The code is sensitive; share it only with an authorized device.

![Pairing QR with illustrated camera scan](docs/demos/en/10_pairing-qr.gif)

Messages sent on either device reach other authorized clients in the same workspace. The next clip records two independent sessions using the same sandbox host and synthetic identities.

![Shared conversation on desktop-size and phone-size screens](docs/demos/en/11_live-chat.gif)

## Start independently

- **Windows:** install Orbis and configure your own workspace. No external account is required. Your host and storage belong to the installation.
- **Android:** install the APK, create a local profile and use notes, tasks, calendars, Kanban, timelines, note graph, reference boards, personal chat/reminders and files without a PC or internet connection.
- **Optional connection:** connect to a desktop host or join a team when you choose. Local personal projects are not automatically uploaded or overwritten by joining a shared project.

To connect to your PC, open Settings → Local synchronization and generate a pairing code. On Android, choose Connect to PC and use the code or QR. Both devices must be on the same accessible private network, with the host running. Guest networks may block device-to-device communication. Do not expose the host by forwarding ports to the internet.

## Tools

- Markdown notes, bidirectional links, graph exploration, draft recovery and optional autosave or manual save.
- Tasks, subtasks, deadlines, recurring tasks, priorities, calendar, custom Kanban columns and timeline.
- Modular workspace with independently resizable panels and named screen layouts.
- Visual reference boards with movable, resizable images and text.
- Chat and reminders, inline audio recording and playback, photos, videos, PDFs and original attachments; scoped conversations and authorship in connected teams.
- File list or grid, on-demand image, PDF and video thumbnails, folder organization and SHA-256 integrity verification.
- Integrated image and video viewers and continuous PDF reader, zoom, search and single- or two-page modes; availability depends on supported formats and local limits.
- Responsive Android local personal workspace and optional connected mode. Home-screen widgets currently depend on connecting to the PC; local personal mode does not yet populate them.
- Connected teams with individual invitations, read/write permissions, task assignment, private conversations, workspace identity and management reports.
- Optional AI integration. The entire workspace works without AI.

## Team collaboration

The host owner creates a team space and generates an individual invitation for each collaborator. An invitation includes the host identity and a restricted credential, never the owner password. The owner can revoke member access, create private chat rooms, assign tasks and customize the Kanban structure.

Messages and files include their source when applicable. The management view displays recorded task completion, deadlines and elapsed time by selected period. It does not measure hours actually worked. The host remains on the private network; no public relay is used.

## Central storage and NAS (Windows)

The administrator can select an empty folder on a disk or mapped NAS via Settings → Central storage / NAS. The host copies and verifies the catalog and original files; the source remains intact. Finish or cancel transfers first, then restart Orbis to switch location.

An OrbisData folder belongs to one host and uses an association and write lock. Other devices access that host's API rather than the NAS directly. Restrict filesystem permissions to the administrator/host account. If the share disappears, the host refuses to start with an alternative copy.

## Optional backup (Windows)

Orbis can make a verified local ZIP of the catalog and original files. Choosing a folder synchronized using Google Drive for desktop allows Drive to sync that backup. Orbis does not encrypt the ZIP; protect the folder and account. This does not replace local PC/Android pairing.

See [desktop documentation](desktop/README.md) for verification and restoration into an empty folder. Preserve current data before any restore.

## Security and updates

The host uses its own credentials and HTTPS certificate. Android validates the PC identity specified in the pairing code. Share installers, not private certificates, codes or catalogs.

Original file bytes are preserved and transfers are verified by SHA-256. The workspace quota and available disk space are separate. Orbis never automatically deletes files just because space is low. Android personal-mode data stays in protected local app storage. English is the default interface language. Brazilian Portuguese, French and Spanish are selectable per device; existing user content stays in its original language. The four localized interfaces were tested in synthetic fixtures; this release has not yet been validated on physical Windows and Android devices.

## Source and development

The main branch contains Android, the connected web workspace and the [native Windows Ruby implementation](ruby-desktop/). Licenses for bundled components are in their respective directories.

## Credits

Created by **Erike Miranda**.
