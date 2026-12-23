# Windows Ruby installers (internal build)

These NSIS installers install the **Ruby/wxRuby Windows application**, not the
previous WPF preview. Per-user install roots are deliberately distinct:
`%LOCALAPPDATA%\Programs\OrbisRuby\app` and
`%LOCALAPPDATA%\Programs\MirandeskRuby\app`. They have their own Ruby
installer marker, Apps/Uninstall registry entry, Start menu shortcut and
optional desktop shortcut. The local AI bridge is bundled per edition and
gets its own Start menu shortcut; it never launches automatically.

The application profile, Orbis identity, workspace data, NAS selection and
Android pairing remain exactly where they were. Installation and
uninstallation affect only the recognized marked Ruby program directory.
The installer waits for the edition (and OrbisHost if applicable) and AI
bridge to be closed; it never kills running processes. Upgrade extracts
the new package and verifies every file exists before moving the old marked
folder aside, then activates the new package and only then removes the old
copy. The launcher independently verifies every payload SHA-256 before
starting the native Ruby program. Root/app directory junctions and symlinks
are refused.

## Source freeze only

Do not stage or publish the live UI before its visual/functional review.
These commands use a fresh release staging directory outside the public
Orbis checkout; the Mirandesk-private endpoint never enters the Orbis
package or source.

```sh
cd /workspace/scratch/e90c81fd84b6/orbis-public/ruby-desktop
R=/workspace/scratch/e90c81fd84b6/ruby-desktop/release-staging
mkdir -p "$R/Orbis" "$R/Mirandesk"
cp -a staging/Orbis/runtime "$R/Orbis/"
cp -a staging/Orbis/runtime "$R/Mirandesk/"
export GOCACHE=/tmp/orbis-gocache
python3 package_runtime.py --existing-runtime --flavor orbis --output "$R/Orbis"
python3 package_runtime.py --existing-runtime --flavor mirandesk --output "$R/Mirandesk"
python3 installer/build-installers.py \
  --staging "$R" --out out \
  --version 2.0.0-ruby-preview.1 --numeric-version 2.0.0.1 \
  --makensis /tmp/native-nsis/root/usr/bin/makensis \
  --nsis-dir /tmp/native-nsis/root/usr/share/nsis
python3 installer/verify-installer.py \
  --sevenzip /tmp/native-nsis/root/usr/lib/7zip/7z \
  out/Orbis-Setup.exe out/Mirandesk-Setup.exe
```

If the pinned runtime needs to be regenerated instead, use
`package_runtime.py --prepare-only --flavor <orbis|mirandesk> --output ...`
on an empty staging directory. The runtime lock must match its 143 PE
module / 25,103 matched import-symbol audit. Update the lock only when the
official archive pins have deliberately changed, not to admit unverified
files.

`runtime-lock.json` is the exact expected set of upstream Ruby/wxWidgets
runtime files, bytes and hashes, including legitimate CA certificates and
gem data. The validator explicitly refuses arbitrary PEM/private files,
profile data, extra application files, symlinks, Windows-path collisions
and unexpected or changed runtime bytes. PDF vendor files must match the
independent `ruby-desktop/vendor/VENDOR-MANIFEST.json` generated from
pin-verified official gems. The root application packages include only the
approved Ruby source, the matching brand assets, attribution licenses, and
the hash-bound launcher manifest. The Orbis and Mirandesk AI bridges are
pinned to their separately verified editions.

## Testing limitations

The installer can be built and archive-extracted on Linux. Verify the
generated receipt SHA and compare every embedded payload file to the receipt
using the script above. This is not execution of the installer or native
Ruby runtime on Windows. Registry registration, desktop shortcuts, Windows
DLL loading, upgrade/uninstall, and preservation of a real existing user
profile must be tested in a Windows 10/11 x64 test account before release.
Do not delete a user's actual workspace or NAS to test this. The build does
not upload or publish artifacts.

## Branded setup design (Preview 4 candidate)
Run `python3 installer/make-brand-art.py` from the Ruby project (Pillow required)
to recreate the bitmap assets from the approved app icons and bundled
JetBrains Mono. The two wizards have independent palettes, title artwork,
header image, welcoming/finish copy and a native opt-in shortcut page. The
progress log uses the app palette. Native Windows controls retain accessible
system interaction. Safety and transactional installation logic are unchanged.
Use a dedicated internal output path until the parity gate permits release.

The Orbis preview.6 font catalog is explicitly locked by `ruby-desktop/assets/fonts/FONT-MANIFEST.json`; package validation checks every font/notice and rejects unexpected files. Preview.6 uses original seven-size Orbis ICO and dedicated Windows identity. Build only the Orbis flavor from this public repository.
