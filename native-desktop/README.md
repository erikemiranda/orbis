# Orbis native desktop — 2.0.0-preview.1
Windows x64 native application, written in C# using WPF on .NET 10. These are genuine WPF controls, native windows, context menus and docking grids. The desktop UI does **not** embed a web browser, WebView, Electron, HTML or JavaScript. OrbisHost.exe runs separately, serving the existing local authenticated API and Android synchronization over pinned TLS on the LAN. All existing data remain in their selected location.

## Build
Install .NET SDK 10 and use `dotnet publish NativeDesktop.csproj -c Release -r win-x64 --self-contained true -p:Flavor=Orbis -o staging/Orbis`. Linux cross-target builds use EnableWindowsTargeting. Include the separately compiled headless OrbisHost.exe next to Orbis.exe (see desktop/NATIVE-HOST.md in the legacy source tree). Build installer via installer/build-installers.py. The native preview uses a separate release channel and must not replace legacy v1.1.2 or its update manifest. The optional local AI bridge may be included as an independent executable.

## Compatibility
Existing team/member authorization, files and APIs are preserved. This preview is designed for real Windows testing first. Cross-compilation and tested API workflows are not equivalent to physical Windows UI verification. No promise of full parity with the old interface until feature-by-feature validation. If an old Orbis host is still active, save work and shut it down through its own Settings before launching the new app. Closing the UI alone leaves a native host available for Android. The Orbis installer never deletes the data profile.

## Data and credentials
No browser profile, no personal tokens or test data included. Native Windows bootstrap checks the local host token against the user's identity file and uses loopback only. HTTPS for remote edition with no redirect forwarding. The original data never move unless the user explicitly requests NAS migration. Authentication and server permissions still enforce access. File upload/download compares hashes and keeps original bytes.

## Automated API tests
Use tests/integration.py with the configured local PHP test executables and the original server checkouts. Fixtures are isolated; never run against live workspaces. 
