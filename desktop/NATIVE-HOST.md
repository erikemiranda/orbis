# Native Windows companion (API 1.1.2)

The optional WPF desktop interface starts an independent companion, not a
browser window. It reads the same local profile and data storage as the
traditional release, including NAS settings, invitations and paired Android
clients. The service continues running when the interface closes.

Build the package payload with the existing desktop build script, then build
the companion (Go 1.24, Windows amd64):

```sh
GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -buildvcs=false -trimpath \
  -ldflags="-s -w -H windowsgui -X main.headlessOnly=true" \
  -o ../native-desktop/staging/OrbisHost.exe ./cmd/launcher
```

The ordinary launcher also accepts `--headless`, but the companion build
defaults to headless mode. Neither headless path starts the browser, asks for
user input, or reports ordinary startup failures using modal dialogs.

- `OrbisHost.exe --headless`: start the service, or exit successfully if
  the same verified native host is already running. Companions contend for
  the same host mutex and fixed port as the traditional launcher.
- `OrbisHost.exe --headless-probe`: read-only verification of a running
  native host using the token from the existing local profile. No host is
  started.
- Exit codes: 0 (compatible host or clean stop), 2 (failure), 3 (different
  version or legacy browser-mode host running), 4 (probe found no trusted
  running host), 5 (another host is still starting). A caller may capture
  stderr for diagnostic text; never log credentials.
- Bootstrap: GET `http://127.0.0.1:39370/orbis/local` with
  `X-Orbis-Local: 1`. Require `nativeHost: true`, the expected API
  `version`, a valid local owner token matching the profile identity, and
  the exact expected loopback origin. Disable redirects and proxy discovery.
- Joining a team still uses the independent joined loopback origin. Keep the
  primary owner origin separate and never send its token to a team.
- Explicit stop: POST `/orbis/native/stop` at the primary loopback origin
  with `X-Orbis-Local: 1` and `Authorization: Bearer <local owner token>`.
  It refuses while another API operation holds the storage gate. The old
  unauthenticated legacy stop route is disabled on a headless host.
- A window closing is not an instruction to shut down the companion. This
  preserves Android and peer synchronization. The user can deliberately
  stop the host, for example before upgrading or moving storage. A version
  conflict must be resolved by saving and stopping the old instance; the
  companion never kills a previous process or silently opens other data.

The companion exposes the existing local API; it does not use a WebView to
present the WPF interface. The embedded web assets remain for compatible
local API use and are never opened by the companion. Android and NAS use
the previously supported private synchronization model.
