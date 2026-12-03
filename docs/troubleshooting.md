# Troubleshooting

- **gh: not logged in** → `gh auth login`, then `gh auth setup-git`.
- **push rejected / auth failed** → `gh auth setup-git`, or use a token with `repo` and `workflow` scopes.
- **Downloads folder not found** → run `termux-setup-storage` and allow access.
- **Build fails on formatting warning** → formatting is informational; run the *Auto Format* workflow.
- **`flutter create` / icon step fails** → open the failing step's log with `monitor-share-fountain.sh --logs`.
- **"App not installed as package conflicts with an existing package"** → the installed copy was signed with a different key. Uninstall it once, then install. Run `scripts/signing-share-fountain.sh create` so all future builds share one key.
- **"App not installed" with a newer-looking file** → versionCode must increase; use the latest artifact, not an older download.
- **Devices don't see each other** → both on the same Wi-Fi/hotspot? Receive switched on? Hotspots and guest Wi-Fi often block broadcast: type the receiver's IP and port on the Send page.
- **Transfer stops when the screen turns off** → keep the app open; background transfer is not implemented yet.
- **`pub get` version conflict in CI** → send the log; versions are wide ranges and only four plugins are used.
- **APK won't install** → enable "install unknown apps" for your file manager.
- **macOS says the app is damaged/unverified** → the build is unsigned; right-click → Open.
- **Old and new phones can't see each other** → the protocol changed between versions (v0.4.0 added device identity). Install the same version on both devices.
- **Security codes don't match** → decline. Someone may be intercepting, or you are connected to the wrong device.
- **Transfer shows Reconnecting** → the connection dropped; it retries 3 times by itself. If it ends as Interrupted, tap Retry: it continues where it stopped.
- **A transfer restarted from zero after Retry** → the file changed in between, or the receiver deleted its partial data (older than 3 days, or a different file list).
- **Sending a folder asks for "All files access"** → Android needs it to read arbitrary folders. Allow it for Share Fountain in system settings.
- **`.sf_partial` folder in the receive folder** → resumable partial data; removed automatically on success and after 3 days.
