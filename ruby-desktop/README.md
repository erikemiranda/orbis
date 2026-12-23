# Orbis Native Windows · 2.0.0-preview.6

Native Ruby/wxRuby3 GUI with no WebView or browser runtime. The Go launcher verifies the exact package manifest and starts the pinned Orbis 1.1.2 local companion, then launches Ruby. This is a preview, not an automatic installation or a replacement of the old release artifacts. The companion, local data and access checks remain unchanged.

## Changes
- Native draggable four-pane workspace, independently detachable windows, physical monitor menu and persisted positions; notes, tasks, Kanban, calendar, timeline, chat, files, graph, references, optional AI, team and management.
- Custom branded per-user setup; original Orbis seven-size Windows icon and independent taskbar identity.
- 30 curated appearances, 69 palette tokens per theme, optional theme accent or user-specified color. The original four neutral palettes remain unchanged. Eleven bundled font families, three system family shortcuts, and real Windows installed-font picker. Preferences remain local, fonts register only inside the process (no OS-wide installation).
- Orbis package excludes the private flavor and all user data, credentials and profiles.

## Verification
The Windows physical fixture used only synthetic data and an isolated loopback server. All 11 font registrations succeeded, Lavanda and Noto Serif were visible in the actual GUI, native font picker opened, and icon sizes were verified. The Linux native GUI test applied all 30 themes and 14 font options and checked persistence. 26 added themes passed key foreground contrast checks, and paired 14 desktop and three narrow views were tested. Native controls retain small visual differences compared with the web interface. Prior preview.4 setup was installed, upgraded and uninstalled in an offline Windows Sandbox preserving a synthetic profile. The final preview.6 installer validates/extracts 3,711 files, including licensed fonts; this exact new setup's complete Windows installation lifecycle was not repeated.

Installer: `Orbis-Setup.exe`, 40,280,966 bytes, SHA-256 `8e658b99ee96bb61bcec077cfff3d1de2c571feedacaf3433b6f76f60b26a915`.

## Build
Use Python 3, pinned upstream archives in `/tmp/ruby-native-toolchain` (see `package_runtime.py`), Go, binutils, NSIS, and the previously verified `desktop/out/Orbis-AI-Bridge.exe` and `native-desktop/staging/OrbisHost.exe`. Rebuild PDF vendor dependencies with `python3 ruby-desktop/fetch_pdf_deps.py`; pinned provenance and exact hashes are checked. The bundled fonts and their original notices are in `ruby-desktop/assets/fonts` and `FONT-MANIFEST.json`.

From this repository, use `python3 ruby-desktop/package_runtime.py --flavor orbis --output /absolute/staging/Orbis`; when reusing already verified runtime, add `--existing-runtime`. Use `python3 ruby-desktop/installer/build-installers.py --staging /absolute/staging --out /absolute/dist --flavor Orbis --version 2.0.0-preview.6 --numeric-version 2.0.0.6` with the pinned NSIS distribution. `verify-installer.py` checks CRC and extracted manifest hashes. Use the Git branch `ruby-native` for this source. No signing keys or real user data belong in the repository. Do not bypass security warnings.
