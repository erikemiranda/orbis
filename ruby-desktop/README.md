# Native Ruby desktop (release candidate)

Real Ruby/wxRuby3 desktop UI; no browser, Edge or WebView. The window system, native input, drag and split panes, reference canvas, file picker and dialogs are wxWidgets controls. The existing authenticated service/storage protocol remains shared with Android/web. Orbis uses its existing independent local host; Mirandesk uses its private deployment. No user data is redistributed.

Features restored: native four-way docking, up to four individually resizeable panels and persisted layout; notes/Markdown and links, task list/Kanban, calendar day/week/month, timeline, chat with image originals and hold-to-record on Windows, files and storage, graph/reference canvases, optional AI with explicit context selection and native PDF text extraction. Orbis adds local pairing, profile, access controls, rooms, company branding, management dashboard, backup and setup. 

Validation: native wxGTK GUI actual pointer gestures and sash resizing with isolated PHP test API; API data mutation/readback, Kanban card movement, file integrity, scoped Orbis roles and QR encoder. A physical Windows test is still required; do not treat a package audit as Windows UI verification. The stable Web and Android channels remain unchanged.

PDF dependencies: run `python3 fetch_pdf_deps.py` from this directory or parent; the script retrieves pinned upstream archives, verifies SHA-256, extracts only libraries and licenses and generates a per-file manifest. Packaging checks these exact files.
